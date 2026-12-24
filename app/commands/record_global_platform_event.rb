# frozen_string_literal: true

class RecordGlobalPlatformEvent < ApplicationCommand
  AGGREGATE_VERSION_INDEX = "index_platform_events_on_aggregate_version"

  def initialize(event_type:, aggregate_type:, aggregate_id:, payload:, metadata: {})
    @event_type = event_type
    @aggregate_type = aggregate_type
    @aggregate_id = aggregate_id
    @payload = payload
    @metadata = metadata
    @topic = OmniModa::KafkaTopics.topic_for(event_type)
  end

  def call
    append_with_version_retry
  end

  private

  def append_with_version_retry(attempts: 3)
    attempt = 0

    begin
      attempt += 1

      PlatformsTransaction.open do
        version = PlatformEvent
          .where(aggregate_type: @aggregate_type, aggregate_id: @aggregate_id)
          .maximum(:version).to_i + 1

        event = PlatformEvent.append!(
          aggregate_type: @aggregate_type,
          aggregate_id: @aggregate_id,
          event_type: @event_type,
          payload: @payload,
          metadata: @metadata,
          occurred_at: Time.current,
          version: version
        )

        PlatformOutboxMessage.create!(
          platform_event_id: event.id,
          topic: @topic,
          event_type: event.event_type,
          payload: OmniModa::EventEnvelope.from_platform_event(event).to_h,
          status: "pending"
        )

        event
      end
    rescue ActiveRecord::RecordNotUnique => e
      raise unless OmniModa::PgUniqueConstraint.match?(e, AGGREGATE_VERSION_INDEX)
      raise if attempt >= attempts

      retry
    end
  end

  module PlatformsTransaction
    module_function

    def open(&block)
      if ActiveRecord::Base.connection.open_transactions.positive?
        ActiveRecord::Base.transaction(requires_new: true, &block)
      else
        ActiveRecord::Base.transaction(&block)
      end
    end
  end
  private_constant :PlatformsTransaction
end
