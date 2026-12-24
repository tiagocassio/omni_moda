# frozen_string_literal: true

require "rails_helper"

RSpec.describe Checkout::Commands::CreateOrderWithPix do
  let(:tenant) { create(:tenant, slug: "checkout-store", name: "Loja Checkout") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Pix") }
  let(:variant) do
    create(:product_variant, product: product, tenant: tenant, branch: branch, sku: "PIX-001",
           price_cents: 14990, stock_total: 5, stock_reserved: 0)
  end
  let(:conversation) do
    create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511888880000",
           customer_name: "Ana Checkout", channel: "whatsapp")
  end

  def dispatch(**overrides)
    within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(
        described_class,
        product_variant: variant,
        tenant: tenant,
        branch: branch,
        conversation: conversation,
        quantity: 2,
        customer_name: "Ana Checkout",
        customer_contact: "5511888880000",
        channel: "whatsapp",
        **overrides
      )
    end
  end

  it "creates the order, item, Pix payment and reservation, then emits order.created" do
    result = dispatch

    expect(result.success).to be(true)
    order = result.order
    payment = result.pix_payment
    reservation = result.reservation

    expect(order).to be_persisted
    expect(order.status).to eq("pending_payment")
    expect(order.channel).to eq("whatsapp")
    expect(order.subtotal_cents).to eq(29_980)
    expect(order.total_cents).to eq(29_980)
    expect(order.conversation_id).to eq(conversation.id)
    expect(order.stock_reservation_id).to eq(reservation.id)

    expect(reservation.status).to eq("converted")
    expect(reservation.quantity).to eq(2)
    expect(payment).to be_persisted
    expect(payment.order_id).to eq(order.id)
    expect(payment.provider).to eq("stub")
    expect(payment.status).to eq("pending")
    expect(payment.amount_cents).to eq(29_980)
    expect(payment.external_reference).to start_with("PIX-")
    expect(payment.qr_code_payload).to include("BR.GOV.BCB.PIX")
    expect(payment.transaction_id).to be_present
    expect(payment.expires_at).to be_present

    within_tenant(tenant, branch: branch) do
      item = order.order_items.first
      expect(item.sku_snapshot).to eq("PIX-001")
      expect(item.title_snapshot).to eq("Vestido Pix")
      expect(item.quantity).to eq(2)
      expect(item.unit_price_cents).to eq(14_990)
      expect(item.total_price_cents).to eq(29_980)
      expect(variant.reload.stock_reserved).to eq(2)

      expect(DomainEvent.where(event_type: "reservation.created").count).to eq(1)
      event = DomainEvent.find_by!(event_type: "order.created")
      expect(event.payload).to include(
        "order_id" => order.id, "code" => order.code, "total_cents" => 29_980, "pix_payment_id" => payment.id
      )
      expect(OutboxMessage.find_by!(event_type: "order.created").topic).to eq("order-created")
    end
  end

  it "links and converts an existing active reservation" do
    reservation = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(
        Inventory::Commands::CreateReservation,
        product_variant: variant, tenant: tenant, branch: branch, conversation: conversation,
        external_customer_reference: "5511888880000", quantity: 1
      ).reservation
    end

    result = dispatch(stock_reservation: reservation, quantity: 1)

    expect(result.success).to be(true)
    expect(result.order.stock_reservation_id).to eq(reservation.id)
    within_tenant(tenant, branch: branch) do
      expect(reservation.reload.status).to eq("converted")
      expect(variant.reload.stock_reserved).to eq(1)
      expect(DomainEvent.where(event_type: "reservation.created").count).to eq(1)
    end
  end

  it "returns the existing order and Pix charge when retried with the same idempotency key" do
    first = dispatch(idempotency_key: "checkout-token-123")
    second = dispatch(idempotency_key: "checkout-token-123")

    expect(first.success).to be(true)
    expect(second.success).to be(true)
    expect(second.order.id).to eq(first.order.id)
    expect(second.pix_payment.id).to eq(first.pix_payment.id)
    expect(second.reservation.id).to eq(first.reservation.id)
    within_tenant(tenant, branch: branch) do
      expect(Order.count).to eq(1)
      expect(Order.find(first.order.id).idempotency_key).to eq("checkout-token-123")
      expect(PixPayment.count).to eq(1)
      expect(StockReservation.count).to eq(1)
      expect(DomainEvent.where(event_type: "order.created").count).to eq(1)
      expect(variant.reload.stock_reserved).to eq(2)
    end
  end

  it "reuses the existing order when the same active reservation is submitted again" do
    reservation = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(
        Inventory::Commands::CreateReservation,
        product_variant: variant, tenant: tenant, branch: branch, conversation: conversation,
        external_customer_reference: "5511888880000", quantity: 1
      ).reservation
    end

    first = dispatch(stock_reservation: reservation, quantity: 1)
    second = dispatch(stock_reservation: reservation, quantity: 1)

    expect(first.success).to be(true)
    expect(second.success).to be(true)
    expect(second.order.id).to eq(first.order.id)
    expect(second.pix_payment.id).to eq(first.pix_payment.id)
    within_tenant(tenant, branch: branch) do
      expect(Order.count).to eq(1)
      expect(PixPayment.count).to eq(1)
      expect(reservation.reload.status).to eq("converted")
      expect(variant.reload.stock_reserved).to eq(1)
      expect(DomainEvent.where(event_type: "order.created").count).to eq(1)
    end
  end

  it "fails without creating anything when stock is insufficient" do
    within_tenant(tenant, branch: branch) { variant.update!(stock_total: 2, stock_reserved: 1) }

    result = dispatch(quantity: 2)

    expect(result.success).to be(false)
    expect(result.error).to include("insufficient stock")
    within_tenant(tenant, branch: branch) do
      expect(Order.count).to eq(0)
      expect(OrderItem.count).to eq(0)
      expect(PixPayment.count).to eq(0)
      expect(StockReservation.count).to eq(0)
      expect(variant.reload.stock_reserved).to eq(1)
    end
  end

  it "rejects an expired reservation" do
    reservation = create(:stock_reservation, tenant: tenant, branch: branch, product_variant: variant,
                         quantity: 1, expires_at: 1.minute.ago)
    result = dispatch(stock_reservation: reservation, quantity: 1)

    expect(result.success).to be(false)
    expect(result.error).to include("expired")
    within_tenant(tenant, branch: branch) { expect(Order.count).to eq(0) }
  end
end
