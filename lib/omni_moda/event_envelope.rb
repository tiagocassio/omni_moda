# frozen_string_literal: true

module OmniModa
  EventEnvelope = Data.define(
    :event_id,
    :tenant_id,
    :branch_id,
    :aggregate_type,
    :aggregate_id,
    :event_type,
    :payload,
    :occurred_at
  ) do
    def self.from_domain_event(event)
      metadata = event.metadata || {}
      new(
        event_id: event.id,
        tenant_id: event.tenant_id,
        branch_id: metadata["branch_id"] || metadata[:branch_id],
        aggregate_type: event.aggregate_type,
        aggregate_id: event.aggregate_id,
        event_type: event.event_type,
        payload: event.payload,
        occurred_at: event.occurred_at
      )
    end

    def self.from_platform_event(event)
      new(
        event_id: event.id,
        tenant_id: nil,
        branch_id: nil,
        aggregate_type: event.aggregate_type,
        aggregate_id: event.aggregate_id,
        event_type: event.event_type,
        payload: event.payload,
        occurred_at: event.occurred_at
      )
    end

    def to_h
      {
        event_id: event_id,
        tenant_id: tenant_id,
        branch_id: branch_id,
        aggregate_type: aggregate_type,
        aggregate_id: aggregate_id,
        event_type: event_type,
        payload: payload,
        occurred_at: occurred_at.iso8601
      }
    end
  end
end
