# frozen_string_literal: true

# Non-tenant consumer base for platform-scoped events (tenant_id null).
class PlatformEventConsumer < Karafka::BaseConsumer
  def consume
    messages.each do |message|
      process_platform_with_idempotency(message) do |payload|
        Rails.logger.info(
          "[Kafka] #{topic.name} platform event processed " \
          "event_type=#{payload['event_type'].inspect} aggregate_id=#{payload['aggregate_id'].inspect}"
        )
      end
    end
  end

  private

  def process_platform_with_idempotency(message, consumer_group: KarafkaApp.config.client_id)
    payload = parse_platform_envelope!(message.raw_payload)
    event_id = payload.fetch("event_id")

    ActiveRecord::Base.transaction do
      acquire_platform_idempotency_lock!(event_id, consumer_group)
      if KafkaProcessedEvent.exists?(event_id: event_id, topic: topic.name, consumer_group: consumer_group)
        return :duplicate
      end

      yield payload
      KafkaProcessedEvent.create!(
        event_id: event_id,
        topic: topic.name,
        consumer_group: consumer_group,
        processed_at: Time.current
      )
    end
    :processed
  rescue InvalidEventEnvelopeError => e
    Rails.logger.error("[Kafka] poison platform envelope skipped: #{e.message}")
    mark_as_consumed(message)
    :invalid
  rescue ActiveRecord::RecordNotUnique => e
    raise unless e.message.include?("index_kafka_processed_events_on_idempotency")

    :duplicate
  end

  def acquire_platform_idempotency_lock!(event_id, consumer_group)
    connection = ActiveRecord::Base.connection
    lock_key = "#{consumer_group}:#{topic.name}:#{event_id}"
    connection.execute("SELECT pg_advisory_xact_lock(hashtextextended(#{connection.quote(lock_key)}, 0))")
  end

  def parse_platform_envelope!(raw_payload)
    payload = JSON.parse(raw_payload)
    payload.fetch("event_id")
    payload
  rescue JSON::ParserError => e
    raise InvalidEventEnvelopeError, "Invalid platform event envelope JSON: #{e.message}"
  rescue KeyError => e
    raise InvalidEventEnvelopeError, "Invalid platform event envelope: missing #{e.key}"
  end
end
