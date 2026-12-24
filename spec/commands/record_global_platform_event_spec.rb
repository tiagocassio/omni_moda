# frozen_string_literal: true

require "rails_helper"

RSpec.describe RecordGlobalPlatformEvent do
  it "appends a platform event and platform outbox message without a tenant" do
    event = CommandBus.dispatch(
      described_class,
      event_type: OmniModa::KafkaTopics::PLATFORM_EVENT,
      aggregate_type: "Platform",
      aggregate_id: SecureRandom.uuid,
      payload: { status: "enabled" },
      metadata: { source: "spec" }
    )

    expect(event).to be_persisted
    expect(event.version).to eq(1)

    outbox = PlatformOutboxMessage.find_by!(platform_event_id: event.id)
    expect(outbox.topic).to eq(OmniModa::KafkaTopics::PLATFORM_EVENT)
    expect(outbox.payload).to include(
      "event_id" => event.id,
      "tenant_id" => nil,
      "branch_id" => nil,
      "event_type" => OmniModa::KafkaTopics::PLATFORM_EVENT
    )
  end

  it "increments the platform aggregate version" do
    aggregate_id = SecureRandom.uuid
    2.times do
      CommandBus.dispatch(
        described_class,
        event_type: OmniModa::KafkaTopics::PLATFORM_EVENT,
        aggregate_type: "Platform",
        aggregate_id: aggregate_id,
        payload: {}
      )
    end

    expect(PlatformEvent.where(aggregate_type: "Platform", aggregate_id: aggregate_id).pluck(:version)).to eq([ 1, 2 ])
  end

  it "rejects unmapped event types" do
    expect do
      described_class.call(
        event_type: "unknown-events",
        aggregate_type: "Platform",
        aggregate_id: SecureRandom.uuid,
        payload: {}
      )
    end.to raise_error(OmniModa::Errors::UnknownEventType)
  end
end
