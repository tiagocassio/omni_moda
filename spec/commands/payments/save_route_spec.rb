# frozen_string_literal: true

require "rails_helper"

RSpec.describe Payments::Commands::SaveRoute do
  let!(:asaas) { create(:payment_integration, provider: "asaas", active: true) }
  let!(:validapay) { create(:payment_integration, provider: "validapay", active: true) }

  it "creates and updates a global route while recording a platform event" do
    result = CommandBus.dispatch(
      described_class,
      provider: "asaas",
      payment_method: "pix",
      priority: 1,
      enabled: true
    )

    expect(result.success).to be(true)
    route = result.route
    expect(route).to have_attributes(
      payment_integration: asaas, payment_method: "pix", priority: 1, enabled: true
    )
    event = PlatformEvent.order(:occurred_at).last
    expect(event.aggregate_type).to eq("PaymentRoute")
    expect(event.aggregate_id).to eq(route.id)
    expect(event.event_type).to eq(OmniModa::KafkaTopics::PAYMENT_ROUTE_UPDATED_EVENT)
    expect(event.payload).to include(
      "route_id" => route.id,
      "payment_integration_id" => asaas.id,
      "provider" => "asaas",
      "payment_method" => "pix",
      "priority" => 1,
      "enabled" => true
    )
    expect(PlatformOutboxMessage.order(:created_at).last.topic).to eq(OmniModa::KafkaTopics::PLATFORM_EVENT)

    update = CommandBus.dispatch(described_class, provider: "asaas", payment_method: "pix", priority: 2, enabled: false)
    expect(update.success).to be(true)
    expect(update.route.reload).to have_attributes(priority: 2, enabled: false)
    expect(PaymentRoute.count).to eq(1)
  end

  it "rejects unsupported methods and missing integrations without platform events" do
    unsupported = CommandBus.dispatch(described_class, provider: "validapay", payment_method: "boleto", priority: 1)
    expect(unsupported.success).to be(false)
    expect(unsupported.error).to be_present

    missing = CommandBus.dispatch(described_class, provider: "pagarme", payment_method: "pix", priority: 1)
    expect(missing.success).to be(false)
    expect(missing.error).to include("not found")
    expect(PaymentRoute.count).to eq(0)
    expect(PlatformEvent.count).to eq(0)
  end
end
