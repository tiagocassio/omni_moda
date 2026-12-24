# frozen_string_literal: true

require "rails_helper"

RSpec.describe Inventory::Commands::CreateReservation do
  let(:tenant) { create(:tenant, slug: "inventory-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Reserva") }
  let(:variant) do
    create(:product_variant, product: product, tenant: tenant, branch: branch, sku: "RES-001",
           price_cents: 12990, stock_total: 4, stock_reserved: 0)
  end
  let(:conversation) { create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511999990000") }

  def dispatch(**overrides)
    within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(
        described_class,
        product_variant: variant,
        tenant: tenant,
        branch: branch,
        conversation: conversation,
        external_customer_reference: "5511999990000",
        quantity: 2,
        **overrides
      )
    end
  end

  it "creates an active reservation, increments stock_reserved and emits the outbox event" do
    freeze_time do
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("RESERVATION_TTL_MINUTES", 15).and_return("20")

      result = dispatch

      expect(result.success).to be(true)
      reservation = result.reservation
      expect(reservation).to be_persisted
      expect(reservation.status).to eq("active")
      expect(reservation.quantity).to eq(2)
      expect(reservation.external_customer_reference).to eq("5511999990000")
      expect(reservation.conversation_id).to eq(conversation.id)
      expect(reservation.expires_at).to be_within(1.second).of(20.minutes.from_now)

      within_tenant(tenant, branch: branch) do
        expect(variant.reload.stock_reserved).to eq(2)
        expect(variant.available_stock).to eq(2)
        event = DomainEvent.find_by!(event_type: "reservation.created")
        expect(event.event_type).to eq("reservation.created")
        expect(event.payload).to include(
          "reservation_id" => reservation.id, "sku" => "RES-001", "quantity" => 2
        )
        outbox = OutboxMessage.find_by!(event_type: "reservation.created")
        expect(outbox.topic).to eq("reservation-created")
        expect(outbox.payload["branch_id"]).to eq(branch.id)
      end
    end
  end

  it "rejects a reservation that exceeds available stock without mutating inventory" do
    within_tenant(tenant, branch: branch) { variant.update!(stock_total: 2, stock_reserved: 1) }

    result = dispatch(quantity: 2)

    expect(result.success).to be(false)
    expect(result.reservation).to be_nil
    expect(result.error).to include("insufficient stock")
    within_tenant(tenant, branch: branch) do
      expect(variant.reload.stock_reserved).to eq(1)
      expect(StockReservation.count).to eq(0)
      expect(DomainEvent.where(event_type: "reservation.created").count).to eq(0)
    end
  end

  it "validates quantity and keeps the CHECK constraint as a last line of defense" do
    result = dispatch(quantity: 0)
    expect(result.success).to be(false)
    expect(result.error).to include("greater than zero")

    within_tenant(tenant, branch: branch) do
      expect do
        variant.update!(stock_reserved: variant.stock_total + 1)
      end.to raise_error(ActiveRecord::RecordInvalid)
      expect(variant.reload.stock_reserved).to eq(0)
    end
  end

  it "does not reserve a variant from another branch" do
    other_branch = create(:branch, tenant: tenant, name: "Filial Reserva", slug: "filial-reserva")
    other_variant = create(:product_variant, product: product, tenant: tenant, branch: other_branch, sku: "RES-002")

    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, product_variant: other_variant, tenant: tenant, branch: branch,
                          external_customer_reference: "5511", quantity: 1)
    end

    expect(result.success).to be(false)
    within_tenant(tenant, branch: other_branch) { expect(other_variant.reload.stock_reserved).to eq(0) }
  end
end
