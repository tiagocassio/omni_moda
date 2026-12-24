# frozen_string_literal: true

require "rails_helper"

RSpec.describe ApplicationConsumer do
  let(:test_consumer_class) do
    Class.new(described_class) do
      attr_reader :processed_payload

      def consume
        messages.each do |message|
          process_with_idempotency(message) do |payload|
            @processed_payload = payload
          end
        end
      end
    end
  end

  let(:tenant) { create(:tenant) }
  let(:topic_double) { instance_double("Karafka topic", name: "product-created") }

  def build_consumer(klass, message, marked_messages)
    topic = topic_double
    consumer = klass.new
    consumer.define_singleton_method(:messages) { [ message ] }
    consumer.define_singleton_method(:topic) { topic }
    consumer.define_singleton_method(:mark_as_consumed) { |msg| marked_messages << msg }
    consumer
  end

  it "marks envelopes missing tenant_id as consumed without idempotency side effects" do
    message = instance_double("Karafka message", raw_payload: { event_id: SecureRandom.uuid }.to_json)
    marked = []
    consumer = build_consumer(test_consumer_class, message, marked)

    consumer.consume

    expect(marked).to eq([ message ])
    expect(KafkaProcessedEvent.count).to eq(0)
  end

  it "processes the event inside the tenant context and records idempotency" do
    event_id = SecureRandom.uuid
    envelope = {
      "event_id" => event_id,
      "tenant_id" => tenant.id,
      "event_type" => OmniModa::KafkaTopics::PRODUCT_CREATED,
      "payload" => { "product_id" => 1 }
    }
    captured_tenant_id = nil
    consumer_class = Class.new(described_class) do
      attr_reader :captured_tenant_id

      def consume
        messages.each do |message|
          process_with_idempotency(message) do |_payload|
            @captured_tenant_id = OmniModa::TenantContext.current_tenant_id
          end
        end
      end
    end
    message = instance_double("Karafka message", raw_payload: envelope.to_json)
    consumer = build_consumer(consumer_class, message, [])

    consumer.consume

    expect(consumer.captured_tenant_id).to eq(tenant.id)
    expect(KafkaProcessedEvent.exists?(event_id: event_id, topic: "product-created")).to be(true)
  end

  it "does not process the same event twice for the same consumer group" do
    event_id = SecureRandom.uuid
    create(:kafka_processed_event, event_id: event_id, topic: "product-created", consumer_group: KarafkaApp.config.client_id)
    envelope = {
      "event_id" => event_id,
      "tenant_id" => tenant.id,
      "event_type" => OmniModa::KafkaTopics::PRODUCT_CREATED,
      "payload" => {}
    }
    calls = 0
    consumer_class = Class.new(described_class) do
      define_method(:consume) do
        messages.each do |message|
          process_with_idempotency(message) do |_payload|
            calls += 1
          end
        end
      end
    end
    message = instance_double("Karafka message", raw_payload: envelope.to_json)
    consumer = build_consumer(consumer_class, message, [])

    consumer.consume

    expect(calls).to eq(0)
    expect(KafkaProcessedEvent.where(event_id: event_id).count).to eq(1)
  end
end
