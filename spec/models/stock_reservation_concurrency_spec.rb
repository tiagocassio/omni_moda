# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Stock reservation concurrency" do
  self.use_transactional_tests = false

  let(:tenant) { create(:tenant, slug: "concurrency-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Última Peça") }
  let(:variant) do
    create(:product_variant, product: product, tenant: tenant, branch: branch, sku: "LAST-001",
           stock_total: 1, stock_reserved: 0)
  end

  after do
    OmniModa::TenantContext.with(tenant, scope: "tenant") do
      ActiveRecord::Base.connection.execute(
        "DELETE FROM pix_payments WHERE tenant_id = #{ActiveRecord::Base.connection.quote(tenant.id)}"
      )
      ActiveRecord::Base.connection.execute(
        "DELETE FROM order_items WHERE tenant_id = #{ActiveRecord::Base.connection.quote(tenant.id)}"
      )
      ActiveRecord::Base.connection.execute(
        "DELETE FROM orders WHERE tenant_id = #{ActiveRecord::Base.connection.quote(tenant.id)}"
      )
      ActiveRecord::Base.connection.execute(
        "DELETE FROM stock_reservations WHERE tenant_id = #{ActiveRecord::Base.connection.quote(tenant.id)}"
      )
      ActiveRecord::Base.connection.execute(
        "DELETE FROM outbox_messages WHERE tenant_id = #{ActiveRecord::Base.connection.quote(tenant.id)}"
      )
      ActiveRecord::Base.connection.execute(
        "DELETE FROM domain_events WHERE tenant_id = #{ActiveRecord::Base.connection.quote(tenant.id)}"
      )
      ActiveRecord::Base.connection.execute(
        "DELETE FROM product_variants WHERE tenant_id = #{ActiveRecord::Base.connection.quote(tenant.id)}"
      )
      ActiveRecord::Base.connection.execute(
        "DELETE FROM products WHERE tenant_id = #{ActiveRecord::Base.connection.quote(tenant.id)}"
      )
      ActiveRecord::Base.connection.execute(
        "DELETE FROM branches WHERE tenant_id = #{ActiveRecord::Base.connection.quote(tenant.id)}"
      )
    end
    Tenant.where(id: tenant.id).delete_all
  end

  it "prevents two concurrent reservations from overselling the last unit" do
    barrier = Queue.new
    results = []

    threads = 2.times.map do |index|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          OmniModa::TenantContext.with(tenant, branch: branch, scope: "branch") do
            barrier.pop
            result = CommandBus.dispatch(
              Inventory::Commands::CreateReservation,
              product_variant: variant,
              tenant: tenant,
              branch: branch,
              external_customer_reference: "customer-#{index}",
              quantity: 1
            )
            results << result
          end
        end
      end
    end

    2.times { barrier << true }
    threads.each(&:join)

    expect(results.count(&:success)).to eq(1)
    expect(results.count { |result| !result.success }).to eq(1)
    within_tenant(tenant, branch: branch) do
      expect(variant.reload.stock_reserved).to eq(1)
      expect(variant.stock_reserved).to be <= variant.stock_total
      expect(StockReservation.where(status: "active").count).to eq(1)
    end
  end
end
