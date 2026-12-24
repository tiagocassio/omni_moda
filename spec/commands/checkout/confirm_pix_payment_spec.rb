# frozen_string_literal: true

require "rails_helper"

RSpec.describe Checkout::Commands::ConfirmPixPayment do
  let(:tenant) { create(:tenant, slug: "pix-confirm-store", name: "Loja Pix") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Confirmado") }
  let(:variant) do
    create(:product_variant, product: product, tenant: tenant, branch: branch, sku: "CONF-001",
           price_cents: 11990, stock_total: 5, stock_reserved: 0)
  end
  let(:conversation) do
    create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511777770000",
           customer_name: "Ana Pix", channel: "whatsapp")
  end

  def create_order!
    within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(
        Checkout::Commands::CreateOrderWithPix,
        product_variant: variant, tenant: tenant, branch: branch, conversation: conversation,
        quantity: 2, customer_name: "Ana Pix", customer_contact: "5511777770000", channel: "whatsapp"
      )
    end
  end

  it "marks payment and order paid, decrements stock once and emits order.paid once" do
    order_result = create_order!
    order = order_result.order
    payment = order_result.pix_payment

    allow(Ai::ChatClient).to receive(:call).and_call_original

    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, pix_payment: payment, payload: { "status" => "paid", "transaction_id" => payment.transaction_id })
    end

    expect(result.success).to be(true)
    expect(result.order.status).to eq("paid")
    expect(result.order.paid_at).to be_present
    expect(result.pix_payment.status).to eq("paid")
    expect(result.pix_payment.paid_at).to be_present
    expect(result.pix_payment.raw_payload).to include("status" => "paid")

    within_tenant(tenant, branch: branch) do
      expect(variant.reload.stock_total).to eq(3)
      expect(variant.stock_reserved).to eq(0)
      expect(DomainEvent.where(event_type: "order.paid").count).to eq(1)
      expect(OutboxMessage.find_by!(event_type: "order.paid").topic).to eq("order-paid")
      outbound = conversation.messages.outbound.last
      expect(outbound).to be_present
      expect(outbound.content).to include(order.code)
      expect(outbound.metadata["source"]).to eq("payment")
    end

    second = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, pix_payment: payment, payload: { "status" => "paid" })
    end

    expect(second.success).to be(true)
    within_tenant(tenant, branch: branch) do
      expect(variant.reload.stock_total).to eq(3)
      expect(variant.stock_reserved).to eq(0)
      expect(DomainEvent.where(event_type: "order.paid").count).to eq(1)
      expect(conversation.messages.outbound.count).to eq(1)
    end
  end

  it "finds the payment by external_reference or transaction_id and reports missing payments" do
    order_result = create_order!
    payment = order_result.pix_payment

    by_reference = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, external_reference: payment.external_reference, payload: {})
    end
    expect(by_reference.success).to be(true)
    expect(by_reference.pix_payment.id).to eq(payment.id)

    missing = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, external_reference: "PIX-NOT-FOUND", payload: {})
    end
    expect(missing.success).to be(false)
    expect(missing.error).to include("not found")
  end

  it "does not confirm when stock is unavailable" do
    order_result = create_order!
    payment = order_result.pix_payment
    within_tenant(tenant, branch: branch) { variant.update!(stock_total: 1, stock_reserved: 1) }

    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, pix_payment: payment, payload: {})
    end

    expect(result.success).to be(false)
    expect(result.error).to include("insufficient stock")
    within_tenant(tenant, branch: branch) do
      expect(payment.reload.status).to eq("pending")
      expect(order_result.order.reload.status).to eq("pending_payment")
      expect(DomainEvent.where(event_type: "order.paid").count).to eq(0)
    end
  end
end
