# frozen_string_literal: true

require "rails_helper"

RSpec.describe Checkout::Commands::CreateOrderWithPix, "idempotency concurrency" do
  self.use_transactional_tests = false

  let(:tenant) { create(:tenant, slug: "checkout-idempotency-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Idempotente") }
  let(:variant) do
    create(:product_variant, product: product, tenant: tenant, branch: branch, sku: "IDEM-001",
           price_cents: 12_990, stock_total: 5, stock_reserved: 0)
  end

  after do
    OmniModa::TenantContext.with(tenant, scope: "tenant") do
      %w[
        pix_payments order_items orders stock_reservations outbox_messages domain_events
        product_variants products branches
      ].each do |table|
        ActiveRecord::Base.connection.execute(
          "DELETE FROM #{table} WHERE tenant_id = #{ActiveRecord::Base.connection.quote(tenant.id)}"
        )
      end
    end
    Tenant.where(id: tenant.id).delete_all
  end

  it "creates one order and one Pix charge when concurrent retries share an idempotency key" do
    barrier = Queue.new
    results = []

    threads = 2.times.map do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          OmniModa::TenantContext.with(tenant, branch: branch, scope: "branch") do
            barrier.pop
            result = CommandBus.dispatch(
              described_class,
              product_variant: variant,
              tenant: tenant,
              branch: branch,
              quantity: 1,
              customer_name: "Ana Checkout",
              customer_contact: "5511888880000",
              channel: "storefront",
              idempotency_key: "concurrent-token-1"
            )
            results << result
          end
        end
      end
    end

    2.times { barrier << true }
    threads.each(&:join)

    expect(results.size).to eq(2)
    expect(results).to all(have_attributes(success: true))
    expect(results.map { |result| result.order.id }.uniq.size).to eq(1)
    expect(results.map { |result| result.pix_payment.id }.uniq.size).to eq(1)
    within_tenant(tenant, branch: branch) do
      expect(Order.where(idempotency_key: "concurrent-token-1").count).to eq(1)
      expect(PixPayment.count).to eq(1)
      expect(StockReservation.count).to eq(1)
      expect(DomainEvent.where(event_type: "order.created").count).to eq(1)
      expect(variant.reload.stock_reserved).to eq(1)
    end
  end
end
