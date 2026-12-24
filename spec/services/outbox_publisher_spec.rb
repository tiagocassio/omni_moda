# frozen_string_literal: true

require "rails_helper"

RSpec.describe OutboxPublisher do
  let(:tenant) { create(:tenant) }
  let(:domain_event_id) { SecureRandom.uuid }
  let(:message) do
    OutboxMessage.new(
      id: SecureRandom.uuid,
      domain_event_id: domain_event_id,
      tenant_id: tenant.id,
      topic: OmniModa::KafkaTopics::DOMAIN_OUTBOX,
      event_type: OmniModa::KafkaTopics::DOMAIN_OUTBOX,
      payload: { "event_id" => domain_event_id },
      status: "pending"
    )
  end

  it "marks a message as published when the producer succeeds" do
    producer = instance_double("producer", produce_sync: true)
    allow(Karafka).to receive(:producer).and_return(producer)
    allow(message).to receive(:reload).and_return(message)
    allow(message).to receive(:update!)

    described_class.publish!(message)

    expect(message).to have_received(:update!).with(
      hash_including(kafka_sent_at: kind_of(Time), status: "published", published_at: kind_of(Time))
    )
    expect(producer).to have_received(:produce_sync).with(
      hash_including(topic: OmniModa::KafkaTopics::DOMAIN_OUTBOX, key: domain_event_id)
    )
  end

  it "permanently fails when the payload is missing event_id" do
    producer = instance_double("producer", produce_sync: true)
    allow(Karafka).to receive(:producer).and_return(producer)
    message.payload = {}
    allow(message).to receive(:reload).and_return(message)
    allow(message).to receive(:update!)

    described_class.publish!(message)

    expect(message).to have_received(:update!).with(
      hash_including(status: "failed", last_error: "Outbox payload missing event_id", permanent_failure: true)
    )
    expect(producer).not_to have_received(:produce_sync)
  end

  it "permanently fails and raises for an unmapped event_type or mismatched topic" do
    allow(message).to receive(:reload).and_return(message)
    allow(message).to receive(:update!)
    message.event_type = "not-mapped"

    expect { described_class.publish!(message) }.to raise_error(OmniModa::Errors::UnknownEventType)
    expect(message).to have_received(:update!).with(hash_including(status: "failed", permanent_failure: true))
  end

  it "skips produce when Kafka already received the payload" do
    producer = instance_double("producer", produce_sync: true)
    allow(Karafka).to receive(:producer).and_return(producer)
    allow(message).to receive(:reload).and_return(message)
    allow(message).to receive(:status).and_return("publishing")
    allow(message).to receive(:kafka_sent_at).and_return(1.minute.ago)
    allow(message).to receive(:update!)

    described_class.publish!(message)

    expect(producer).not_to have_received(:produce_sync)
    expect(message).to have_received(:update!).with(hash_including(status: "published"))
  end

  describe ".publish_pending!" do
    it "publishes pending messages under the tenant RLS context" do
      producer = instance_double("producer", produce_sync: true)
      allow(Karafka).to receive(:producer).and_return(producer)

      within_tenant(tenant) do
        aggregate_id = SecureRandom.uuid
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::PRODUCT_CREATED,
          aggregate_type: "Product",
          aggregate_id: aggregate_id,
          payload: { product_id: aggregate_id }
        )
        expect(OutboxMessage.pending.count).to eq(1)
      end

      described_class.publish_pending!

      within_tenant(tenant) do
        expect(OutboxMessage.where(status: "published").count).to eq(1)
      end
      expect(producer).to have_received(:produce_sync).once
    end

    it "continues publishing other messages when one publish fails" do
      producer = instance_double("producer")
      allow(Karafka).to receive(:producer).and_return(producer)
      attempts = 0
      allow(producer).to receive(:produce_sync) do
        attempts += 1
        raise StandardError, "broker down" if attempts == 1

        true
      end

      within_tenant(tenant) do
        2.times do
          aggregate_id = SecureRandom.uuid
          CommandBus.dispatch(
            RecordDomainEvent,
            event_type: OmniModa::KafkaTopics::PRODUCT_UPDATED,
            aggregate_type: "Product",
            aggregate_id: aggregate_id,
            payload: { product_id: aggregate_id }
          )
        end
        expect(OutboxMessage.pending.count).to eq(2)
      end

      expect { described_class.publish_pending! }.not_to raise_error

      within_tenant(tenant) do
        expect(OutboxMessage.where(status: "failed").count).to eq(1)
        expect(OutboxMessage.where(status: "published").count).to eq(1)
      end
      expect(producer).to have_received(:produce_sync).twice
    end

    it "reclaims stale publishing messages and publishes them" do
      producer = instance_double("producer", produce_sync: true)
      allow(Karafka).to receive(:producer).and_return(producer)

      within_tenant(tenant) do
        aggregate_id = SecureRandom.uuid
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::PRODUCT_CREATED,
          aggregate_type: "Product",
          aggregate_id: aggregate_id,
          payload: { product_id: aggregate_id }
        )
        OutboxMessage.pending.sole.update_columns(
          status: "publishing",
          publishing_claimed_at: 16.minutes.ago,
          updated_at: Time.current
        )
      end

      described_class.publish_pending!

      within_tenant(tenant) do
        message = OutboxMessage.sole
        expect(message.status).to eq("published")
        expect(message.last_error).to be_nil
      end
      expect(producer).to have_received(:produce_sync).once
    end
  end
end
