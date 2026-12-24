# frozen_string_literal: true

class DomainEventConsumer < ApplicationConsumer
  def consume
    messages.each do |message|
      process_with_idempotency(message) do |payload|
        Rails.logger.info(
          "[Kafka] #{topic.name} domain event processed " \
          "event_type=#{payload['event_type'].inspect} aggregate_id=#{payload['aggregate_id'].inspect}"
        )
      end
    end
  end
end
