# frozen_string_literal: true

class RecordDomainEvent < ApplicationCommand
  AGGREGATE_VERSION_INDEX = "index_domain_events_on_aggregate_version"

  def initialize(event_type:, aggregate_type:, aggregate_id:, payload:, topic: nil, metadata: {}, branch_id: nil)
    @event_type = event_type
    @aggregate_type = aggregate_type
    @aggregate_id = aggregate_id
    @payload = payload
    @topic = topic || OmniModa::KafkaTopics.topic_for(event_type)
    @metadata = metadata
    @branch_id = branch_id
  end

  def call
    tenant = OmniModa::TenantContext.current_or_raise!
    OmniModa::KafkaTopics.topic_for(@event_type)
    if @topic != OmniModa::KafkaTopics.topic_for(@event_type)
      raise OmniModa::Errors::UnknownEventType, "Topic #{@topic.inspect} does not match event_type #{@event_type.inspect}"
    end

    append_with_version_retry(tenant: tenant)
  end

  private

  def append_with_version_retry(tenant:, attempts: 3)
    attempt = 0

    begin
      attempt += 1

      with_optional_transaction do
        version = OmniModa::DomainEventVersionFunction.next_version(
          aggregate_type: @aggregate_type,
          aggregate_id: @aggregate_id
        )
        metadata = @metadata.merge(branch_id: branch_id).compact

        event = DomainEvent.append!(
          aggregate_type: @aggregate_type,
          aggregate_id: @aggregate_id,
          event_type: @event_type,
          payload: @payload,
          metadata: metadata,
          occurred_at: Time.current,
          version: version,
          tenant_id: tenant.tenant_id
        )

        OutboxMessage.create!(
          domain_event_id: event.id,
          tenant_id: event.tenant_id,
          topic: @topic,
          event_type: event.event_type,
          payload: OmniModa::EventEnvelope.from_domain_event(event).to_h,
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

  def with_optional_transaction(&block)
    if ActiveRecord::Base.connection.open_transactions.positive?
      ActiveRecord::Base.transaction(requires_new: true) do
        OmniModa::TenantRls.apply_write_scope!
        yield
      end
    else
      OmniModa::TenantRls.write_transaction(&block)
    end
  end

  def branch_id
    @branch_id || OmniModa::TenantContext.current_branch_id
  end
end
