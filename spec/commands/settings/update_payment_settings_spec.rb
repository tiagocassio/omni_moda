# frozen_string_literal: true

require "rails_helper"

RSpec.describe Settings::Commands::UpdatePaymentSettings do
  let(:tenant) { create(:tenant, slug: "settings-store") }

  it "stores the provider and encrypted ValidaPay credentials" do
    result = within_tenant(tenant) do
      CommandBus.dispatch(
        described_class,
        tenant: tenant,
        attributes: {
          "payment_provider" => " validapay ",
          "validapay_client_id" => "client-123",
          "validapay_client_secret" => "secret-123",
          "validapay_webhook_secret" => "webhook-123"
        }
      )
    end

    expect(result.success).to be(true)
    tenant.reload
    expect(tenant.payment_provider).to eq("validapay")
    expect(tenant.validapay_client_id).to eq("client-123")
    expect(tenant.validapay_client_secret).to eq("secret-123")
    expect(tenant.validapay_webhook_secret).to eq("webhook-123")
    expect(tenant.read_attribute_before_type_cast(:validapay_client_secret)).not_to eq("secret-123")
    expect(tenant.inspect).not_to include("client-123", "secret-123", "webhook-123")
    event = within_tenant(tenant) { DomainEvent.order(:version).last }
    expect(event.event_type).to eq(OmniModa::KafkaTopics::TENANT_PAYMENT_SETTINGS_UPDATED_EVENT)
    expect(event.payload).to include(
      "payment_provider" => "validapay",
      "validapay_credentials_configured" => true,
      "validapay_webhook_configured" => true
    )
    expect(event.payload.to_json).not_to include("secret-123", "webhook-123", "client-123")
  end

  it "keeps saved credentials when secret fields are blank" do
    within_tenant(tenant) do
      tenant.update!(
        payment_provider: "validapay",
        validapay_client_id: "client-old",
        validapay_client_secret: "secret-old",
        validapay_webhook_secret: "webhook-old"
      )
    end

    result = within_tenant(tenant) do
      CommandBus.dispatch(
        described_class,
        tenant: tenant,
        attributes: {
          "payment_provider" => "validapay",
          "validapay_client_id" => "",
          "validapay_client_secret" => "secret-new",
          "validapay_webhook_secret" => ""
        }
      )
    end

    expect(result.success).to be(true)
    tenant.reload
    expect(tenant.validapay_client_id).to eq("client-old")
    expect(tenant.validapay_client_secret).to eq("secret-new")
    expect(tenant.validapay_webhook_secret).to eq("webhook-old")
  end

  it "clears credentials when requested" do
    within_tenant(tenant) do
      tenant.update!(
        payment_provider: "validapay",
        validapay_client_id: "client-old",
        validapay_client_secret: "secret-old",
        validapay_webhook_secret: "webhook-old"
      )
    end

    result = within_tenant(tenant) do
      CommandBus.dispatch(
        described_class,
        tenant: tenant,
        attributes: {
          "payment_provider" => "stub",
          "clear_validapay_credentials" => "1"
        }
      )
    end

    expect(result.success).to be(true)
    tenant.reload
    expect(tenant.payment_provider).to eq("stub")
    expect(tenant.validapay_client_id).to be_nil
    expect(tenant.validapay_client_secret).to be_nil
    expect(tenant.validapay_webhook_secret).to be_nil
  end

  it "returns a failed result for an unsupported provider" do
    result = within_tenant(tenant) do
      CommandBus.dispatch(described_class, tenant: tenant, attributes: { "payment_provider" => "invalid" })
    end

    expect(result.success).to be(false)
    expect(result.error).to include("não está incluído na lista")
    expect(tenant.reload.payment_provider).to be_nil
  end
end
