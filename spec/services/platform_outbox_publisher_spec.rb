# frozen_string_literal: true

require "rails_helper"

RSpec.describe PlatformOutboxPublisher do
  it "publishes pending platform messages through Kafka" do
    producer = instance_double("producer", produce_sync: true)
    allow(Karafka).to receive(:producer).and_return(producer)

    event = CommandBus.dispatch(
      RecordGlobalPlatformEvent,
      event_type: OmniModa::KafkaTopics::PLATFORM_EVENT,
      aggregate_type: "Platform",
      aggregate_id: SecureRandom.uuid,
      payload: { status: "ready" }
    )

    described_class.publish_pending!

    outbox = PlatformOutboxMessage.find_by!(platform_event_id: event.id)
    expect(outbox.status).to eq("published")
    expect(producer).to have_received(:produce_sync).with(
      hash_including(topic: OmniModa::KafkaTopics::PLATFORM_EVENT, key: event.id.to_s)
    )
  end

  it "permanently fails and raises on an unmapped event type" do
    event = PlatformEvent.append!(
      aggregate_type: "Platform", aggregate_id: SecureRandom.uuid, event_type: OmniModa::KafkaTopics::PLATFORM_EVENT,
      payload: {}, metadata: {}, occurred_at: Time.current, version: 1
    )
    message = PlatformOutboxMessage.create!(
      platform_event_id: event.id,
      topic: "unknown-topic",
      event_type: "unknown-event",
      payload: { event_id: event.id },
      status: "pending"
    )

    expect { described_class.publish!(message) }.to raise_error(OmniModa::Errors::UnknownEventType)

    message.reload
    expect(message.status).to eq("failed")
    expect(message.permanent_failure).to be(true)
  end

  it "reclaims stale publishing claims and retries failed messages" do
    producer = instance_double("producer", produce_sync: true)
    allow(Karafka).to receive(:producer).and_return(producer)

    event = CommandBus.dispatch(
      RecordGlobalPlatformEvent,
      event_type: OmniModa::KafkaTopics::PLATFORM_EVENT,
      aggregate_type: "Platform",
      aggregate_id: SecureRandom.uuid,
      payload: {}
    )
    outbox = PlatformOutboxMessage.find_by!(platform_event_id: event.id)
    outbox.update_columns(status: "publishing", publishing_claimed_at: 1.hour.ago, updated_at: Time.current)

    described_class.publish_pending!

    expect(outbox.reload.status).to eq("published")
  end
end
