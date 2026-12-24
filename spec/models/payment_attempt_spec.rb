# frozen_string_literal: true

require "rails_helper"

RSpec.describe PaymentAttempt, type: :model do
  let(:tenant) { create(:tenant, slug: "attempt-model-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:order) { create(:order, tenant: tenant, branch: branch, total_cents: 4_990) }
  let!(:integration) { create(:payment_integration, provider: "validapay", active: true) }

  it "validates status, method, provider, duration and order ownership" do
    attempt = build(:payment_attempt, tenant: tenant, branch: branch, order: order,
                    payment_integration: integration, provider: "Validapay", payment_method: "pix")
    expect(attempt).to be_valid
    expect(attempt.provider).to eq("validapay")

    expect(build(:payment_attempt, tenant: tenant, branch: branch, order: order, payment_method: "cash")).not_to be_valid
    expect(build(:payment_attempt, tenant: tenant, branch: branch, order: order, status: "bogus")).not_to be_valid
    expect(build(:payment_attempt, tenant: tenant, branch: branch, order: order, duration_milliseconds: -1)).not_to be_valid
    other_order = create(:order, tenant: tenant, branch: branch, total_cents: 1_000)
    expect(build(:payment_attempt, tenant: tenant, branch: branch, order: other_order, branch_id: nil)).not_to be_valid
  end

  it "records a winning attempt link on the PixPayment" do
    payment = within_tenant(tenant) do
      create(:pix_payment, tenant: tenant, branch: branch, order: order, provider: "validapay",
             external_reference: "PIX-W", transaction_id: "TX-W", amount_cents: 4_990)
    end
    attempt = create(:payment_attempt, :succeeded, tenant: tenant, branch: branch, order: order,
                     payment_integration: integration, provider: "validapay", pix_payment: payment)

    within_tenant(tenant) do
      expect(payment.reload.winning_attempt).to eq(attempt)
      expect(attempt.reload.pix_payment).to eq(payment)
    end
  end
end
