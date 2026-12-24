# frozen_string_literal: true

require "rails_helper"

RSpec.describe PlatformOutboxMessage, type: :model do
  let(:event) do
    PlatformEvent.append!(
      aggregate_type: "Platform", aggregate_id: SecureRandom.uuid, event_type: OmniModa::KafkaTopics::PLATFORM_EVENT,
      payload: {}, metadata: {}, occurred_at: Time.current, version: 1
    )
  end

  it "validates status and unique platform_event_id" do
    message = described_class.create!(
      platform_event_id: event.id, topic: OmniModa::KafkaTopics::PLATFORM_EVENT,
      event_type: OmniModa::KafkaTopics::PLATFORM_EVENT, payload: { event_id: event.id }, status: "pending"
    )

    expect(message).to be_persisted
    duplicate = described_class.new(
      platform_event_id: event.id, topic: OmniModa::KafkaTopics::PLATFORM_EVENT,
      event_type: OmniModa::KafkaTopics::PLATFORM_EVENT, payload: { event_id: event.id }, status: "pending"
    )
    invalid_status = described_class.new(
      platform_event_id: SecureRandom.uuid, topic: OmniModa::KafkaTopics::PLATFORM_EVENT,
      event_type: OmniModa::KafkaTopics::PLATFORM_EVENT, payload: {}, status: "unknown"
    )

    expect(duplicate).not_to be_valid
    expect(invalid_status).not_to be_valid
  end

  it "scopes pending and retryable failed messages" do
    pending_message = described_class.create!(
      platform_event_id: SecureRandom.uuid, topic: OmniModa::KafkaTopics::PLATFORM_EVENT,
      event_type: OmniModa::KafkaTopics::PLATFORM_EVENT, payload: {}, status: "pending"
    )
    failed_message = described_class.create!(
      platform_event_id: SecureRandom.uuid, topic: OmniModa::KafkaTopics::PLATFORM_EVENT,
      event_type: OmniModa::KafkaTopics::PLATFORM_EVENT, payload: {}, status: "failed",
      updated_at: 1.hour.ago, publish_attempts: 1
    )

    expect(described_class.pending).to include(pending_message)
    expect(described_class.retryable_failed).to include(failed_message)
  end
end
