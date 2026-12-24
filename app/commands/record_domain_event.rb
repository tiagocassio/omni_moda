# frozen_string_literal: true

class RecordDomainEvent < ApplicationCommand
  AGGREGATE_VERSION_INDEX = "index_domain_events_on_aggregate_version"

  def initialize(event_type:, aggregate_type:, aggregate_id:, payload:, topic: nil, metadata: {})
    @event_type = event_type
    @aggregate_type = aggregate_type
    @aggregate_id = aggregate_id
    @payload = payload
    @topic = topic || event_type
    @metadata = metadata
  end

  def call
    tenant = OmniModa::TenantContext.current_or_raise!
    append_with_version_retry(tenant: tenant)
  end

  private

  def append_with_version_retry(tenant:, attempts: 3)
    attempt = 0

    begin
      attempt += 1

      with_optional_transaction do
        version = DomainEvent
          .where(aggregate_type: @aggregate_type, aggregate_id: @aggregate_id)
          .maximum(:version).to_i + 1

        event = DomainEvent.append!(
          aggregate_type: @aggregate_type,
          aggregate_id: @aggregate_id,
          event_type: @event_type,
          payload: @payload,
          metadata: @metadata,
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
      raise unless aggregate_version_collision?(e)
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

  def aggregate_version_collision?(error)
    error.message.include?(AGGREGATE_VERSION_INDEX)
  end
end
