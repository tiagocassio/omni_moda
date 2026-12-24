# frozen_string_literal: true

require "rails_helper"

RSpec.describe Checkout::ConfirmPixPaymentJob, type: :job do
  let(:tenant) { create(:tenant, slug: "confirm-job-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Job Pix") }
  let(:variant) do
    create(:product_variant, product: product, tenant: tenant, branch: branch, sku: "JOBPIX-001",
           price_cents: 8990, stock_total: 2, stock_reserved: 0)
  end

  it "confirms the payment idempotently inside the tenant context" do
    order_result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(
        Checkout::Commands::CreateOrderWithPix,
        product_variant: variant, tenant: tenant, branch: branch, quantity: 1,
        customer_name: "Ana", customer_contact: "5511", channel: "admin"
      )
    end
    payment = order_result.pix_payment

    described_class.perform_now(tenant_id: tenant.id, pix_payment_id: payment.id,
                                payload: { "status" => "paid", "transaction_id" => payment.transaction_id })
    described_class.perform_now(tenant_id: tenant.id, pix_payment_id: payment.id,
                                payload: { "status" => "paid", "transaction_id" => payment.transaction_id })

    within_tenant(tenant, branch: branch) do
      expect(payment.reload.status).to eq("paid")
      expect(order_result.order.reload.status).to eq("paid")
      expect(variant.reload.stock_total).to eq(1)
      expect(variant.stock_reserved).to eq(0)
      expect(DomainEvent.where(event_type: "order.paid").count).to eq(1)
    end
  end

  it "ignores unknown tenants" do
    expect do
      described_class.perform_now(tenant_id: SecureRandom.uuid, pix_payment_id: SecureRandom.uuid)
    end.not_to raise_error
  end
end
