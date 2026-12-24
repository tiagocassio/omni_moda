# frozen_string_literal: true

require "rails_helper"

RSpec.describe PlatformEventConsumer do
  let(:topic_double) { instance_double("Karafka topic", name: OmniModa::KafkaTopics::PLATFORM_EVENT) }

  def build_consumer(message)
    topic = topic_double
    consumer = described_class.new
    consumer.define_singleton_method(:messages) { [ message ] }
    consumer.define_singleton_method(:topic) { topic }
    consumer.define_singleton_method(:mark_as_consumed) { |_message| nil }
    consumer
  end

  it "processes platform envelopes without tenant context and records idempotency" do
    event_id = SecureRandom.uuid
    envelope = {
      "event_id" => event_id,
      "tenant_id" => nil,
      "branch_id" => nil,
      "event_type" => OmniModa::KafkaTopics::PLATFORM_EVENT,
      "payload" => {}
    }
    message = instance_double("Karafka message", raw_payload: envelope.to_json)

    build_consumer(message).consume

    expect(KafkaProcessedEvent.exists?(
      event_id: event_id,
      topic: OmniModa::KafkaTopics::PLATFORM_EVENT,
      consumer_group: KarafkaApp.config.client_id
    )).to be(true)
  end

  it "skips duplicate platform events" do
    event_id = SecureRandom.uuid
    create(:kafka_processed_event, event_id: event_id, topic: OmniModa::KafkaTopics::PLATFORM_EVENT,
                                   consumer_group: KarafkaApp.config.client_id)
    envelope = { "event_id" => event_id, "tenant_id" => nil, "payload" => {} }
    message = instance_double("Karafka message", raw_payload: envelope.to_json)

    expect { build_consumer(message).consume }.not_to change(KafkaProcessedEvent, :count)
  end
end
