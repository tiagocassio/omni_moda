# frozen_string_literal: true

require "rails_helper"

RSpec.describe Payments::PixProvider do
  let(:tenant) { create(:tenant, slug: "pix-provider-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:order) { create(:order, tenant: tenant, branch: branch, total_cents: 12_990) }

  around do |example|
    keys = %w[PIX_PROVIDER PAYMENTS_STUB PIX_STUB]
    saved = keys.index_with { |key| ENV[key] }
    example.run
  ensure
    keys.each { |key| saved[key].nil? ? ENV.delete(key) : ENV[key] = saved[key] }
  end

  before do
    %w[PIX_PROVIDER PAYMENTS_STUB PIX_STUB].each { |key| ENV.delete(key) }
    Rails.cache.clear
  end

  it "defaults to the deterministic stub when no global routes exist in development/test" do
    result = within_tenant(tenant, branch: branch) do
      described_class.for(tenant: tenant, branch: branch).create_payment(order: order)
    end

    expect(result.success).to be(true)
    expect(result.provider).to eq("stub")
    expect(result.external_reference).to start_with("PIX-")
    expect(result.transaction_id.length).to eq(32)
    expect(result.qr_code_payload).to include("BR.GOV.BCB.PIX")
    expect(result.qr_code_payload).to include(result.external_reference)
    expect(result.amount_cents).to eq(12_990)
    expect(result.expires_at).to be_present
    expect(result.raw_payload).to include(
      "provider" => "stub", "amount_cents" => 12_990, "external_reference" => result.external_reference
    )
    within_tenant(tenant, branch: branch) do
      expect(PaymentAttempt.order(:started_at).last).to have_attributes(provider: "stub", status: "succeeded")
    end
  end

  it "uses explicit amount and expiry when provided" do
    expiry = 30.minutes.from_now
    result = within_tenant(tenant, branch: branch) do
      described_class.create_payment(order: order, tenant: tenant, branch: branch, amount_cents: 500, expires_at: expiry)
    end

    expect(result.expires_at).to be_within(1.second).of(expiry)
    expect(result.raw_payload["amount_cents"]).to eq(500)
  end

  it "raises for an unsupported provider" do
    expect do
      described_class.for(tenant: tenant, provider: "unknown-provider")
    end.to raise_error(Payments::PixProvider::ConfigurationError)
  end

  it "never silently stubs a remote provider in production" do
    allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))

    expect do
      within_tenant(tenant, branch: branch) do
        described_class.for(tenant: tenant, branch: branch).create_payment(order: order)
      end
    end.to raise_error(Payments::PixProvider::ConfigurationError, /No payment route configured/)
  end

  it "validates webhook tokens and HMAC signatures using the global integration credentials" do
    integration = create(:payment_integration, :stub, credentials: { "webhook_secret" => "pix-secret" })
    headers = ActiveSupport::HashWithIndifferentAccess.new

    expect(described_class.webhook_authorized?(provider: "stub", integration: integration, raw_body: "{}", headers: headers)).to be(false)
    token_headers = headers.merge("X-Webhook-Token" => "pix-secret")
    expect(described_class.webhook_authorized?(provider: "stub", integration: integration, raw_body: "{}", headers: token_headers)).to be(true)
    expect(
      described_class.webhook_authorized?(provider: "stub", integration: integration, raw_body: "{}", headers: headers, params: { "token" => "pix-secret" })
    ).to be(true)
    signature = "sha256=#{OpenSSL::HMAC.hexdigest("SHA256", "pix-secret", "{}")}"
    signed = headers.merge("X-Pix-Signature" => signature)
    expect(described_class.webhook_authorized?(provider: "stub", integration: integration, raw_body: "{}", headers: signed)).to be(true)
  end

  it "detects paid statuses and extracts references" do
    expect(described_class.paid_webhook_payload?({ "status" => "paid" })).to be(true)
    expect(described_class.paid_webhook_payload?({ "payment" => { "status" => "approved" } })).to be(true)
    expect(described_class.paid_webhook_payload?({ "status" => "pending" })).to be(false)
    expect(described_class.payment_reference_from({ "external_reference" => "PIX-1" })).to eq("PIX-1")
    expect(described_class.payment_transaction_id_from({ "payment" => { "txid" => "TX-1" } })).to eq("TX-1")
    expect(described_class.payment_transaction_id_from({ "transaction_id" => "TX-2" })).to eq("TX-2")
  end
end
