# frozen_string_literal: true

require "rails_helper"

RSpec.describe Inventory::ExpireReservationsJob, type: :job do
  let(:tenant) { create(:tenant, slug: "expire-job-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant) }
  let(:variant) do
    create(:product_variant, product: product, tenant: tenant, branch: branch, sku: "JOB-001",
           stock_total: 3, stock_reserved: 0)
  end

  it "releases expired reservations and records reservation.expired" do
    reservation = create(:stock_reservation, tenant: tenant, branch: branch, product_variant: variant,
                         quantity: 2, expires_at: 1.minute.ago)
    within_tenant(tenant, branch: branch) { variant.update!(stock_reserved: 2) }

    described_class.perform_now

    within_tenant(tenant, branch: branch) do
      expect(reservation.reload.status).to eq("expired")
      expect(variant.reload.stock_reserved).to eq(0)
      expect(DomainEvent.where(event_type: "reservation.expired").count).to eq(1)
    end
  end

  it "supports a targeted tenant id" do
    reservation = create(:stock_reservation, tenant: tenant, branch: branch, product_variant: variant,
                         quantity: 1, expires_at: 1.minute.ago)
    within_tenant(tenant, branch: branch) { variant.update!(stock_reserved: 1) }

    described_class.perform_now(tenant.id)

    within_tenant(tenant, branch: branch) { expect(reservation.reload.status).to eq("expired") }
  end
end
