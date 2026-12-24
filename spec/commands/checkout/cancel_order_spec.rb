# frozen_string_literal: true

require "rails_helper"

RSpec.describe Checkout::Commands::CancelOrder do
  let(:tenant) { create(:tenant, slug: "cancel-order-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Cancelado") }
  let(:variant) do
    create(:product_variant, product: product, tenant: tenant, branch: branch, sku: "CANC-001",
           price_cents: 9990, stock_total: 4, stock_reserved: 0)
  end

  def create_order!
    within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(
        Checkout::Commands::CreateOrderWithPix,
        product_variant: variant, tenant: tenant, branch: branch, quantity: 1,
        customer_name: "Ana", customer_contact: "5511", channel: "admin"
      )
    end
  end

  it "cancels a pending order, releases its reservation and emits both events" do
    order_result = create_order!
    order = order_result.order

    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, order: order, reason: "customer request")
    end

    expect(result.success).to be(true)
    expect(result.order.status).to eq("cancelled")
    within_tenant(tenant, branch: branch) do
      expect(variant.reload.stock_reserved).to eq(0)
      expect(order.stock_reservation.reload.status).to eq("cancelled")
      expect(order.pix_payments.pending.count).to eq(0)
      expect(DomainEvent.where(event_type: "order.cancelled").count).to eq(1)
      expect(DomainEvent.where(event_type: "reservation.released").count).to eq(1)
      expect(OutboxMessage.find_by!(event_type: "order.cancelled").topic).to eq("order-cancelled")
    end
  end

  it "refuses to cancel a paid order" do
    order_result = create_order!
    within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(Checkout::Commands::ConfirmPixPayment, pix_payment: order_result.pix_payment, payload: {})
    end

    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, order: order_result.order)
    end

    expect(result.success).to be(false)
    expect(result.error).to include("paid orders cannot be cancelled")
  end
end
