# frozen_string_literal: true

require "rails_helper"

RSpec.describe Inventory::Commands::ReleaseExpiredReservations do
  let(:tenant) { create(:tenant, slug: "expiry-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant) }
  let(:variant) do
    create(:product_variant, product: product, tenant: tenant, branch: branch, sku: "EXP-001",
           stock_total: 5, stock_reserved: 0)
  end

  it "releases expired active reservations, decrements stock and emits reservation.expired" do
    expired = create(:stock_reservation, tenant: tenant, branch: branch, product_variant: variant,
                     quantity: 2, expires_at: 1.minute.ago)
    active = create(:stock_reservation, tenant: tenant, branch: branch, product_variant: variant,
                    quantity: 1, expires_at: 10.minutes.from_now)
    within_tenant(tenant, branch: branch) { variant.update!(stock_reserved: 3) }

    result = within_tenant(tenant, scope: "tenant") do
      CommandBus.dispatch(described_class, tenant: tenant)
    end

    expect(result.success).to be(true)
    expect(result.released_count).to eq(1)
    expect(result.reservations.map(&:id)).to eq([ expired.id ])

    within_tenant(tenant, branch: branch) do
      expect(expired.reload.status).to eq("expired")
      expect(expired.released_at).to be_present
      expect(active.reload.status).to eq("active")
      expect(variant.reload.stock_reserved).to eq(1)
      event = DomainEvent.find_by!(event_type: "reservation.expired")
      expect(event.payload).to include("reservation_id" => expired.id, "sku" => "EXP-001", "quantity" => 2)
      expect(OutboxMessage.find_by!(event_type: "reservation.expired").topic).to eq("reservation-expired")
    end
  end

  it "never lets stock_reserved go below zero and ignores non-active reservations" do
    overdue = create(:stock_reservation, tenant: tenant, branch: branch, product_variant: variant,
                     quantity: 3, expires_at: 1.minute.ago)
    create(:stock_reservation, :cancelled, tenant: tenant, branch: branch, product_variant: variant,
           quantity: 1, expires_at: 1.minute.ago)
    within_tenant(tenant, branch: branch) { variant.update!(stock_reserved: 1) }

    result = within_tenant(tenant, scope: "tenant") do
      CommandBus.dispatch(described_class, tenant: tenant)
    end

    expect(result.released_count).to eq(1)
    within_tenant(tenant, branch: branch) do
      expect(variant.reload.stock_reserved).to eq(0)
      expect(overdue.reload.status).to eq("expired")
    end
  end

  it "processes all tenants when no tenant is supplied" do
    other_tenant = create(:tenant, slug: "expiry-other")
    other_branch = within_tenant(other_tenant) { other_tenant.headquarters_branch }
    other_variant = create(:product_variant, product: create(:product, tenant: other_tenant), tenant: other_tenant,
                           branch: other_branch, stock_total: 2, stock_reserved: 1)
    other_reservation = create(:stock_reservation, tenant: other_tenant, branch: other_branch,
                               product_variant: other_variant, quantity: 1, expires_at: 1.minute.ago)
    create(:stock_reservation, tenant: tenant, branch: branch, product_variant: variant,
           quantity: 1, expires_at: 1.minute.ago)
    within_tenant(tenant, branch: branch) { variant.update!(stock_reserved: 1) }

    result = CommandBus.dispatch(described_class)

    expect(result.released_count).to eq(2)
    within_tenant(other_tenant, branch: other_branch) do
      expect(other_variant.reload.stock_reserved).to eq(0)
      expect(other_reservation.reload.status).to eq("expired")
    end
  end
end
