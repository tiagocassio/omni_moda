# frozen_string_literal: true

require "rails_helper"

RSpec.describe Payments::Commands::SaveIntegration do
  before { Rails.cache.clear }

  it "creates and updates a global integration while recording a secret-free platform event" do
    result = CommandBus.dispatch(
      described_class,
      provider: " Validapay ",
      active: true,
      settings: { base_url: "https://sandbox.validapay.com.br" },
      credentials: { client_id: "cid", client_secret: "super-secret", webhook_secret: "whsec" }
    )

    expect(result.success).to be(true)
    integration = result.integration
    expect(integration).to be_persisted
    expect(integration.provider).to eq("validapay")
    expect(integration.active).to be(true)
    expect(integration.settings_data).to eq("base_url" => "https://sandbox.validapay.com.br")
    expect(integration.reload.credentials).to include("client_secret" => "super-secret")

    event = PlatformEvent.order(:occurred_at).last
    expect(event.aggregate_type).to eq("PaymentIntegration")
    expect(event.aggregate_id).to eq(integration.id)
    expect(event.event_type).to eq(OmniModa::KafkaTopics::PAYMENT_INTEGRATION_UPDATED_EVENT)
    expect(event.payload).to include(
      "integration_id" => integration.id,
      "provider" => "validapay",
      "active" => true,
      "created" => true,
      "credential_keys" => %w[client_id client_secret webhook_secret]
    )
    expect(event.payload.to_json).not_to include("super-secret", "whsec")
    expect(PlatformOutboxMessage.order(:created_at).last).to have_attributes(
      topic: OmniModa::KafkaTopics::PLATFORM_EVENT,
      event_type: OmniModa::KafkaTopics::PAYMENT_INTEGRATION_UPDATED_EVENT
    )

    update = CommandBus.dispatch(described_class, provider: "validapay", active: false, settings: { environment: "sandbox" })
    expect(update.success).to be(true)
    expect(update.integration.reload.active).to be(false)
    expect(update.integration.settings_data).to include(
      "base_url" => "https://sandbox.validapay.com.br", "environment" => "sandbox"
    )
    expect(update.integration.credentials).to include("client_secret" => "super-secret")
    expect(PlatformEvent.order(:occurred_at).last.payload["created"]).to be(false)
  end

  it "returns validation failures without recording platform events" do
    result = CommandBus.dispatch(described_class, provider: "not-a-provider", active: true)

    expect(result.success).to be(false)
    expect(result.error).to be_present
    expect(PlatformEvent.count).to eq(0)
  end
end
