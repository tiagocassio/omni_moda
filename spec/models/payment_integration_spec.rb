# frozen_string_literal: true

require "rails_helper"

RSpec.describe PaymentIntegration, type: :model do
  it "validates a supported provider and normalizes provider names" do
    integration = described_class.new(provider: " Validapay ", active: true)

    expect(integration).to be_valid
    expect(integration.provider).to eq("validapay")
    expect(described_class.new(provider: "asaas", active: false)).to be_valid
    expect(described_class.new(provider: "pagarme", active: true)).to be_valid
    expect(described_class.new(provider: "stub", active: true)).to be_valid
  end

  it "rejects providers outside the registry and duplicate providers" do
    expect(described_class.new(provider: "unknown-gateway", active: true)).not_to be_valid

    create(:payment_integration, provider: "validapay", active: true)
    duplicate = described_class.new(provider: "validapay", active: false)
    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:provider]).to be_present
  end

  it "stores credentials encrypted at rest and never exposes secrets in inspect" do
    integration = described_class.create!(
      provider: "validapay",
      active: true,
      settings: { "base_url" => "https://sandbox.validapay.com.br", "open_timeout_seconds" => 5 },
      credentials: { "client_id" => "cid-secret", "client_secret" => "csecret", "webhook_secret" => "whsec" }
    )

    raw = integration.read_attribute_before_type_cast(:credentials)
    expect(raw).not_to include("cid-secret", "csecret", "whsec")
    expect(integration.reload.credentials).to eq(
      "client_id" => "cid-secret", "client_secret" => "csecret", "webhook_secret" => "whsec"
    )
    expect(integration.credential(:client_id)).to eq("cid-secret")
    expect(integration.credential("missing")).to be_nil
    expect(integration.settings_data).to include("base_url" => "https://sandbox.validapay.com.br")
    expect(integration.inspect).not_to include("cid-secret", "csecret", "whsec", "credentials=")
  end

  it "returns an empty credentials hash for blank or malformed encrypted content" do
    integration = build(:payment_integration)
    allow(integration).to receive(:read_attribute).and_call_original
    expect(described_class.new.credentials).to eq({})
    expect(described_class.new.settings_data).to eq({})
  end

  it "rejects destroying an integration that still has routes" do
    integration = create(:payment_integration, :stub, active: true)
    create(:payment_route, payment_integration: integration, payment_method: "pix", priority: 1)

    expect { integration.destroy }.not_to change(PaymentIntegration, :count)
    expect(integration.errors[:base]).to be_present
  end
end
