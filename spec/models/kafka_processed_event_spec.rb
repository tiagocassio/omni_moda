# frozen_string_literal: true

require "rails_helper"

RSpec.describe KafkaProcessedEvent, type: :model do
  it "enforces idempotency per event, topic and consumer group" do
    event_id = SecureRandom.uuid
    create(:kafka_processed_event, event_id: event_id)

    duplicate = build(:kafka_processed_event, event_id: event_id)

    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:event_id]).to be_present
  end

  it "allows the same event in another consumer group" do
    event_id = SecureRandom.uuid
    create(:kafka_processed_event, event_id: event_id, consumer_group: "group-a")

    other = build(:kafka_processed_event, event_id: event_id, consumer_group: "group-b")

    expect(other).to be_valid
  end
end
