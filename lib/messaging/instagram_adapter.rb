# frozen_string_literal: true

module Messaging
  class InstagramAdapter < BaseAdapter
    DEFAULT_GRAPH_BASE_URL = "https://graph.facebook.com/v23.0"

    def channel
      "instagram"
    end

    def parse_webhook(payload)
      data = stringify_payload(payload)
      entries = data["entry"].is_a?(Array) ? data["entry"] : [ data ]
      entries.flat_map do |entry|
        events = entry["messaging"].is_a?(Array) ? entry["messaging"] : [ entry ]
        events.filter_map { |event| build_inbound(event) }
      end
    end

    def send_message(conversation:, body:, external_message_id: nil)
      message_id = external_message_id.presence || "ig-#{SecureRandom.uuid}"
      token = credential(:instagram_access_token)
      ig_user_id = credential(:ig_user_id)
      return delivery_success(message_id) if stub_delivery? || token.blank? || ig_user_id.blank?

      response = post_json(
        "#{graph_base_url}/#{ig_user_id}/messages",
        body: { recipient: { id: conversation.contact_external_id }, message: { text: body } },
        headers: { "Authorization" => "Bearer #{token}" }
      )
      delivery_success(response["message_id"].presence || message_id)
    rescue Errors::DeliveryError => e
      delivery_failure(e.message)
    end

    private

    def build_inbound(event)
      message = event["message"]
      return if !message.is_a?(Hash) || message["is_echo"]

      sender = event["sender"].is_a?(Hash) ? event["sender"] : {}
      sender_id = sender["id"].presence || event["sender_id"].presence || event["from"].presence
      thread_id = event["external_thread_id"].presence || sender_id
      body = inbound_body(message)
      return if thread_id.blank? || body.blank?

      InboundMessage.new(
        channel: "instagram",
        external_thread_id: thread_id,
        external_message_id: message["mid"].presence || message["id"].presence || event["external_message_id"],
        sender_id: sender_id,
        sender_name: sender["name"].presence || event["sender_name"],
        body: body,
        received_at: parse_timestamp(event["timestamp"] || message["timestamp"]),
        ig_media_id: event["ig_media_id"].presence || message.dig("reply_to", "story", "id").presence,
        sku: event["sku"].presence || message["sku"],
        handoff_requested: event["handoff_requested"] || message["handoff_requested"] ||
          event.dig("metadata", "handoff_requested"),
        metadata: event["metadata"].is_a?(Hash) ? event["metadata"] : {}
      )
    end

    def inbound_body(message)
      message["text"].presence || message["body"].presence ||
        message.dig("attachment", "payload", "title").presence
    end

    def graph_base_url
      ENV.fetch("INSTAGRAM_GRAPH_BASE_URL", DEFAULT_GRAPH_BASE_URL).delete_suffix("/")
    end
  end
end
