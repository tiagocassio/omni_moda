# frozen_string_literal: true

require "rails_helper"

RSpec.describe Order, type: :model do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }

  it "generates a code when blank and validates totals and status" do
    order = build(:order, tenant: tenant, branch: branch, code: nil, total_cents: -1, status: "unknown")

    within_tenant(tenant, scope: "tenant") do
      expect(order).not_to be_valid
      expect(order.errors[:total_cents]).to be_present
      expect(order.errors[:status]).to be_present
    end

    valid = build(:order, tenant: tenant, branch: branch, code: nil)
    expect(valid).to be_valid
    expect(valid.code).to start_with("ORD-")
  end

  it "enforces unique code per tenant" do
    create(:order, tenant: tenant, branch: branch, code: "ORD-UNICO")
    duplicate = build(:order, tenant: tenant, branch: branch, code: "ORD-UNICO")

    within_tenant(tenant, scope: "tenant") do
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:code]).to be_present
    end
  end

  it "rejects reservations and conversations from another branch" do
    other_branch = create(:branch, tenant: tenant, name: "Outra Filial", slug: "outra-order")
    other_conversation = create(:conversation, tenant: tenant, branch: other_branch)
    other_variant = create(:product_variant, product: create(:product, tenant: tenant), tenant: tenant,
                           branch: other_branch)
    reservation = create(:stock_reservation, tenant: tenant, branch: other_branch, product_variant: other_variant)
    order = build(:order, tenant: tenant, branch: branch, conversation: other_conversation,
                  stock_reservation: reservation)

    within_tenant(tenant, scope: "tenant") do
      expect(order).not_to be_valid
      expect(order.errors[:conversation]).to be_present
      expect(order.errors[:stock_reservation]).to be_present
    end
  end

  it "reports paid? from status or paid_at" do
    expect(build(:order, status: "paid")).to be_paid
    expect(build(:order, status: "pending_payment", paid_at: Time.current)).to be_paid
    expect(build(:order, status: "pending_payment", paid_at: nil)).not_to be_paid
  end
end
