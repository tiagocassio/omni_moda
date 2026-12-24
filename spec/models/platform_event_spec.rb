# frozen_string_literal: true

require "rails_helper"

RSpec.describe PlatformEvent, type: :model do
  it "appends global platform events and keeps them immutable" do
    event = described_class.append!(
      aggregate_type: "Platform",
      aggregate_id: SecureRandom.uuid,
      event_type: OmniModa::KafkaTopics::PLATFORM_EVENT,
      payload: { status: "ready" },
      metadata: {},
      occurred_at: Time.current,
      version: 1
    )

    expect(event).to be_persisted
    expect(event).to be_readonly
    expect { event.update!(payload: { status: "changed" }) }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { event.destroy! }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end

  it "validates required fields and aggregate version uniqueness" do
    invalid = described_class.new
    expect(invalid).not_to be_valid

    aggregate_id = SecureRandom.uuid
    described_class.create!(
      aggregate_type: "Platform", aggregate_id: aggregate_id, event_type: OmniModa::KafkaTopics::PLATFORM_EVENT,
      payload: {}, metadata: {}, occurred_at: Time.current, version: 1
    )
    duplicate = described_class.new(
      aggregate_type: "Platform", aggregate_id: aggregate_id, event_type: OmniModa::KafkaTopics::PLATFORM_EVENT,
      payload: {}, metadata: {}, occurred_at: Time.current, version: 1
    )
    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end
end
