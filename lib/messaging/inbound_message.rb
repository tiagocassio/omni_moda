# frozen_string_literal: true

module Messaging
  InboundMessage = Data.define(
    :channel,
    :external_user_id,
    :customer_name,
    :external_message_id,
    :text,
    :media_url,
    :instagram_media_id,
    :comment_id,
    :sku,
    :raw_payload,
    :received_at,
    :handoff_requested,
    :metadata
  ) do
    SKU_PATTERN = /(?:\bSKU\b[\s:#-]*|(?<![A-Z0-9])SKU(?=[0-9]))([A-Z0-9][A-Z0-9._-]*)/i

    def initialize(channel:, external_user_id:, customer_name: nil, external_message_id: nil,
                   text: "", media_url: nil, instagram_media_id: nil, comment_id: nil, sku: nil,
                   raw_payload: {}, received_at: nil, handoff_requested: false, metadata: {})
      normalized_text = text.to_s.strip
      super(
        channel: channel.to_s,
        external_user_id: external_user_id.to_s.strip,
        customer_name: customer_name.to_s.strip.presence,
        external_message_id: external_message_id.to_s.strip.presence,
        text: normalized_text,
        media_url: media_url.to_s.strip.presence,
        instagram_media_id: instagram_media_id.to_s.strip.presence,
        comment_id: comment_id.to_s.strip.presence,
        sku: sku.to_s.strip.presence || extract_sku(normalized_text),
        raw_payload: raw_payload.is_a?(Hash) ? raw_payload : {},
        received_at: normalize_time(received_at),
        handoff_requested: boolean_value(handoff_requested),
        metadata: (metadata || {}).to_h.deep_stringify_keys
      )
    end

    def handoff_requested?
      handoff_requested
    end

    private

    def extract_sku(value)
      match = value.to_s.match(SKU_PATTERN)
      match && match[1].presence
    end

    def normalize_time(value)
      return value if value.is_a?(Time) || value.is_a?(ActiveSupport::TimeWithZone)
      return Time.current if value.blank?

      Time.zone.parse(value.to_s) || Time.current
    rescue ArgumentError
      Time.current
    end

    def boolean_value(value)
      [ true, 1, "1", "true" ].include?(value)
    end
  end
end
