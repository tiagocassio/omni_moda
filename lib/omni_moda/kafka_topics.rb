# frozen_string_literal: true

module OmniModa
  module KafkaTopics
    DOMAIN_OUTBOX = "domain-outbox"
    PLATFORM_EVENT = "platform-event"

    PRODUCT_CREATED = "product-created"
    PRODUCT_UPDATED = "product-updated"
    PRODUCT_DESTROYED = "product-destroyed"
    PRODUCT_VARIANT_STOCK_ADJUSTED = "product-variant-stock-adjusted"
    PRODUCT_EMBEDDING_GENERATED = "product-embedding-generated"

    SOCIAL_POST_CREATED = "social-post-created"
    SOCIAL_POST_RETRY_REQUESTED = "social-post-retry-requested"
    SOCIAL_HIGHLIGHT_PINNED = "social-highlight-pinned"
    SOCIAL_POST_PUBLISHED = "social-post-published"
    SOCIAL_POST_FAILED = "social-post-failed"

    BRANCH_CREATED = "branch-created"
    BRANCH_UPDATED = "branch-updated"
    MEMBERSHIP_ROLE_ASSIGNED = "membership-role-assigned"
    TENANT_PAYMENT_SETTINGS_UPDATED = "tenant-payment-settings-updated"
    TENANT_PAYMENT_SETTINGS_UPDATED_EVENT = "tenant.payment_settings_updated"

    CONVERSATION_OPENED = "conversation-opened"
    MESSAGE_RECEIVED = "message-received"
    MESSAGE_SENT = "message-sent"
    CONVERSATION_HANDOFF_REQUESTED = "conversation-handoff-requested"

    CONVERSATION_OPENED_EVENT = "conversation.opened"
    MESSAGE_RECEIVED_EVENT = "message.received"
    MESSAGE_SENT_EVENT = "message.sent"
    CONVERSATION_HANDOFF_REQUESTED_EVENT = "conversation.handoff_requested"

    AGENT_RUN_COMPLETED = "agent-run-completed"
    AGENT_HANDOFF_TRIGGERED = "agent-handoff-triggered"
    AGENT_RUN_FAILED = "agent-run-failed"

    AGENT_RUN_COMPLETED_EVENT = "agent.run_completed"
    AGENT_HANDOFF_TRIGGERED_EVENT = "agent.handoff_triggered"
    AGENT_RUN_FAILED_EVENT = "agent.run_failed"

    RESERVATION_CREATED = "reservation-created"
    RESERVATION_EXPIRED = "reservation-expired"
    RESERVATION_RELEASED = "reservation-released"
    ORDER_CREATED = "order-created"
    ORDER_PAID = "order-paid"
    ORDER_CANCELLED = "order-cancelled"

    RESERVATION_CREATED_EVENT = "reservation.created"
    RESERVATION_EXPIRED_EVENT = "reservation.expired"
    RESERVATION_RELEASED_EVENT = "reservation.released"
    ORDER_CREATED_EVENT = "order.created"
    ORDER_PAID_EVENT = "order.paid"
    ORDER_CANCELLED_EVENT = "order.cancelled"

    TRY_ON_CONSENT_GRANTED = "try-on-consent-granted"
    TRY_ON_CONSENT_REVOKED = "try-on-consent-revoked"
    TRY_ON_REQUESTED = "try-on-requested"
    TRY_ON_COMPLETED = "try-on-completed"
    TRY_ON_FAILED = "try-on-failed"
    TRY_ON_PURGED = "try-on-purged"

    TRY_ON_CONSENT_GRANTED_EVENT = "try_on.consent_granted"
    TRY_ON_CONSENT_REVOKED_EVENT = "try_on.consent_revoked"
    TRY_ON_REQUESTED_EVENT = "try_on.requested"
    TRY_ON_COMPLETED_EVENT = "try_on.completed"
    TRY_ON_FAILED_EVENT = "try_on.failed"
    TRY_ON_PURGED_EVENT = "try_on.purged"

    EVENT_TYPE_ALIASES = {
      CONVERSATION_OPENED_EVENT => CONVERSATION_OPENED,
      TENANT_PAYMENT_SETTINGS_UPDATED_EVENT => TENANT_PAYMENT_SETTINGS_UPDATED,
      MESSAGE_RECEIVED_EVENT => MESSAGE_RECEIVED,
      MESSAGE_SENT_EVENT => MESSAGE_SENT,
      CONVERSATION_HANDOFF_REQUESTED_EVENT => CONVERSATION_HANDOFF_REQUESTED,
      AGENT_RUN_COMPLETED_EVENT => AGENT_RUN_COMPLETED,
      AGENT_HANDOFF_TRIGGERED_EVENT => AGENT_HANDOFF_TRIGGERED,
      AGENT_RUN_FAILED_EVENT => AGENT_RUN_FAILED,
      RESERVATION_CREATED_EVENT => RESERVATION_CREATED,
      RESERVATION_EXPIRED_EVENT => RESERVATION_EXPIRED,
      RESERVATION_RELEASED_EVENT => RESERVATION_RELEASED,
      ORDER_CREATED_EVENT => ORDER_CREATED,
      ORDER_PAID_EVENT => ORDER_PAID,
      ORDER_CANCELLED_EVENT => ORDER_CANCELLED,
      TRY_ON_CONSENT_GRANTED_EVENT => TRY_ON_CONSENT_GRANTED,
      TRY_ON_CONSENT_REVOKED_EVENT => TRY_ON_CONSENT_REVOKED,
      TRY_ON_REQUESTED_EVENT => TRY_ON_REQUESTED,
      TRY_ON_COMPLETED_EVENT => TRY_ON_COMPLETED,
      TRY_ON_FAILED_EVENT => TRY_ON_FAILED,
      TRY_ON_PURGED_EVENT => TRY_ON_PURGED
    }.freeze

    PUBLISH_ONLY = [
      BRANCH_CREATED,
      BRANCH_UPDATED,
      MEMBERSHIP_ROLE_ASSIGNED,
      TENANT_PAYMENT_SETTINGS_UPDATED,
      CONVERSATION_OPENED,
      MESSAGE_RECEIVED,
      MESSAGE_SENT,
      CONVERSATION_HANDOFF_REQUESTED,
      AGENT_RUN_COMPLETED,
      AGENT_HANDOFF_TRIGGERED,
      AGENT_RUN_FAILED,
      RESERVATION_CREATED,
      RESERVATION_EXPIRED,
      RESERVATION_RELEASED,
      ORDER_CREATED,
      ORDER_PAID,
      ORDER_CANCELLED,
      TRY_ON_CONSENT_GRANTED,
      TRY_ON_CONSENT_REVOKED,
      TRY_ON_REQUESTED,
      TRY_ON_COMPLETED,
      TRY_ON_FAILED,
      TRY_ON_PURGED
    ].freeze

    ROUTED = [
      DOMAIN_OUTBOX,
      PLATFORM_EVENT,
      PRODUCT_CREATED,
      PRODUCT_UPDATED,
      PRODUCT_DESTROYED,
      PRODUCT_VARIANT_STOCK_ADJUSTED,
      PRODUCT_EMBEDDING_GENERATED,
      SOCIAL_POST_CREATED,
      SOCIAL_POST_RETRY_REQUESTED,
      SOCIAL_HIGHLIGHT_PINNED,
      SOCIAL_POST_PUBLISHED,
      SOCIAL_POST_FAILED
    ].freeze

    ALL = (ROUTED + PUBLISH_ONLY).freeze
    EVENT_TO_TOPIC = ALL.index_by { |name| name }.freeze

    module_function

    def topic_for(event_type)
      EVENT_TO_TOPIC.fetch(canonical_event_type(event_type))
    rescue KeyError
      raise OmniModa::Errors::UnknownEventType, "Unmapped Kafka event type: #{event_type.inspect}"
    end

    def valid_event_type?(event_type)
      EVENT_TO_TOPIC.key?(event_type.to_s) || EVENT_TYPE_ALIASES.key?(event_type.to_s)
    end

    def routed?(event_type)
      ROUTED.include?(canonical_event_type(event_type))
    end

    def publish_only?(event_type)
      PUBLISH_ONLY.include?(canonical_event_type(event_type))
    end

    def canonical_event_type(event_type)
      EVENT_TYPE_ALIASES.fetch(event_type.to_s, event_type.to_s)
    end
  end
end
