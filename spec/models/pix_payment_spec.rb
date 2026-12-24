# frozen_string_literal: true

require "rails_helper"

RSpec.describe PixPayment, type: :model do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:order) { create(:order, tenant: tenant, branch: branch) }

  it "validates status, amount, expiry and unique external reference" do
    payment = build(:pix_payment, order: order, tenant: tenant, branch: branch, status: "unknown",
                    amount_cents: -1, expires_at: nil, provider: "")

    within_tenant(tenant, scope: "tenant") do
      expect(payment).not_to be_valid
      expect(payment.errors[:status]).to be_present
      expect(payment.errors[:amount_cents]).to be_present
      expect(payment.errors[:expires_at]).to be_present
      expect(payment.errors[:provider]).to be_present
    end

    create(:pix_payment, order: order, tenant: tenant, branch: branch, external_reference: "PIX-DUP")
    duplicate = build(:pix_payment, order: order, tenant: tenant, branch: branch, external_reference: "PIX-DUP")
    within_tenant(tenant, scope: "tenant") do
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:external_reference]).to be_present
    end
  end

  it "rejects an order from another branch" do
    other_branch = create(:branch, tenant: tenant, name: "Filial Pix", slug: "filial-pix")
    payment = build(:pix_payment, order: order, tenant: tenant, branch: other_branch)

    within_tenant(tenant, scope: "tenant") do
      expect(payment).not_to be_valid
      expect(payment.errors[:order]).to be_present
    end
  end

  it "allows only one pending payment per order" do
    create(:pix_payment, order: order, tenant: tenant, branch: branch, status: "pending")
    duplicate = build(:pix_payment, order: order, tenant: tenant, branch: branch, status: "pending")

    within_tenant(tenant, scope: "tenant") do
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:order]).to include("já possui um pagamento Pix pendente")
    end
  end

  it "reports paid? and pending_or_paid scope" do
    pending_payment = create(:pix_payment, order: order, tenant: tenant, branch: branch)
    paid_payment = create(:pix_payment, :paid, order: order, tenant: tenant, branch: branch)
    create(:pix_payment, :expired, order: order, tenant: tenant, branch: branch)

    within_tenant(tenant, scope: "tenant") do
      expect(pending_payment).not_to be_paid
      expect(paid_payment).to be_paid
      expect(described_class.pending_or_paid.pluck(:id)).to contain_exactly(pending_payment.id, paid_payment.id)
    end
  end
end
