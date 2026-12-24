# frozen_string_literal: true

require "rails_helper"

RSpec.describe StockReservation, type: :model do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant) }
  let(:variant) { create(:product_variant, product: product, tenant: tenant, branch: branch) }

  it "validates quantity, expiry and status" do
    reservation = build(:stock_reservation, tenant: tenant, branch: branch, product_variant: variant,
                        quantity: 0, status: "paused", expires_at: nil)

    within_tenant(tenant, scope: "tenant") do
      expect(reservation).not_to be_valid
      expect(reservation.errors[:quantity]).to be_present
      expect(reservation.errors[:status]).to be_present
      expect(reservation.errors[:expires_at]).to be_present
    end
  end

  it "rejects a variant from another branch and conversation from another branch" do
    other_branch = create(:branch, tenant: tenant, name: "Outra Filial", slug: "outra-reserva")
    other_variant = create(:product_variant, product: product, tenant: tenant, branch: other_branch)
    other_conversation = create(:conversation, tenant: tenant, branch: other_branch)
    reservation = build(:stock_reservation, tenant: tenant, branch: branch, product_variant: other_variant,
                        conversation: other_conversation)

    within_tenant(tenant, scope: "tenant") do
      expect(reservation).not_to be_valid
      expect(reservation.errors[:product_variant]).to be_present
      expect(reservation.errors[:conversation]).to be_present
    end
  end

  it "detects overdue active reservations and active_at?" do
    active = create(:stock_reservation, tenant: tenant, branch: branch, product_variant: variant,
                    expires_at: 10.minutes.from_now)
    overdue = create(:stock_reservation, tenant: tenant, branch: branch, product_variant: variant,
                     expires_at: 1.minute.ago)
    expired = create(:stock_reservation, :expired, tenant: tenant, branch: branch, product_variant: variant,
                     expires_at: 1.minute.ago)

    within_tenant(tenant, scope: "tenant") do
      expect(described_class.due_for_expiration.pluck(:id)).to eq([ overdue.id ])
      expect(active.active_at?).to be(true)
      expect(overdue.active_at?).to be(false)
      expect(expired).to be_expired
    end
  end
end
