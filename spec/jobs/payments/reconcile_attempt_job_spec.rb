# frozen_string_literal: true

require "rails_helper"

RSpec.describe Payments::ReconcileAttemptJob, type: :job do
  let(:tenant) { create(:tenant, slug: "reconcile-job-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:order) { create(:order, tenant: tenant, branch: branch, total_cents: 9_990) }
  let!(:integration) { create(:payment_integration, provider: "validapay", active: true) }
  let!(:attempt) do
    create(:payment_attempt, :unknown, tenant: tenant, branch: branch, order: order,
           payment_integration: integration, provider: "validapay")
  end

  it "leaves an unknown attempt untouched when the adapter has no reconciliation lookup" do
    described_class.perform_now(tenant_id: tenant.id, attempt_id: attempt.id)

    within_tenant(tenant) { expect(attempt.reload.status).to eq("unknown") }
  end

  it "marks an unknown attempt succeeded and attaches the reconciled payment" do
    result = Payments::PixProvider::Result.new(
      success: true,
      provider: "validapay",
      external_reference: "PIX-RECONCILED-1",
      transaction_id: "cha_reconciled_1",
      qr_code_payload: "000201reconciled",
      qr_code_url: nil,
      expires_at: 15.minutes.from_now,
      raw_payload: { "amount_cents" => 9_990 },
      error: nil
    )
    adapter = double("adapter", reconcile_pix_charge: result)
    allow(Payments::Providers::ValidapayProvider).to receive(:new).and_return(adapter)

    described_class.perform_now(tenant_id: tenant.id, attempt_id: attempt.id)

    within_tenant(tenant) do
      attempt.reload
      expect(attempt.status).to eq("succeeded")
      expect(attempt.pix_payment).to be_present
      expect(attempt.pix_payment.external_reference).to eq("PIX-RECONCILED-1")
      expect(attempt.metadata["reconciled"]).to be(true)
    end
  end

  it "does not create a second payment when the order already has one" do
    within_tenant(tenant) do
      create(:pix_payment, tenant: tenant, branch: branch, order: order, provider: "stub",
             external_reference: "PIX-WINNER", transaction_id: "TX-WINNER", amount_cents: 9_990)
    end
    result = Payments::PixProvider::Result.new(
      success: true, provider: "validapay", external_reference: "PIX-RECONCILED-2", transaction_id: "cha_2",
      qr_code_payload: "qr", qr_code_url: nil, expires_at: 15.minutes.from_now,
      raw_payload: {}, error: nil
    )
    adapter = double("adapter", reconcile_pix_charge: result)
    allow(Payments::Providers::ValidapayProvider).to receive(:new).and_return(adapter)

    described_class.perform_now(tenant_id: tenant.id, attempt_id: attempt.id)

    within_tenant(tenant) do
      expect(PixPayment.where(order_id: order.id).count).to eq(1)
      expect(attempt.reload.status).to eq("failed")
      expect(attempt.error_code).to eq("duplicate_order_payment")
    end
  end

  it "ignores attempts that are not unknown or missing tenants" do
    within_tenant(tenant) { attempt.update!(status: "failed", finished_at: Time.current) }

    expect { described_class.perform_now(tenant_id: tenant.id, attempt_id: attempt.id) }.not_to raise_error
    expect { described_class.perform_now(tenant_id: SecureRandom.uuid, attempt_id: attempt.id) }.not_to raise_error
  end
end
