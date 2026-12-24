# frozen_string_literal: true

module Messaging
  InboundMessage = Data.define(
    :channel,
    :external_thread_id,
    :external_message_id,
    :sender_id,
    :sender_name,
    :body,
    :received_at,
    :ig_media_id,
    :sku,
    :handoff_requested,
    :metadata
  ) do
    def initialize(channel:, external_thread_id:, external_message_id: nil, sender_id: nil,
                   sender_name: nil, body: "", received_at: nil, ig_media_id: nil,
                   sku: nil, handoff_requested: false, metadata: {})
      super(
        channel: channel.to_s,
        external_thread_id: external_thread_id.to_s.strip,
        external_message_id: external_message_id.to_s.strip.presence,
        sender_id: sender_id.to_s.strip.presence,
        sender_name: sender_name.to_s.strip.presence,
        body: body.to_s.strip,
        received_at: normalize_time(received_at),
        ig_media_id: ig_media_id.to_s.strip.presence,
        sku: sku.to_s.strip.presence,
        handoff_requested: boolean_value(handoff_requested),
        metadata: (metadata || {}).to_h
      )
    end

    def handoff_requested?
      handoff_requested
    end

    private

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
