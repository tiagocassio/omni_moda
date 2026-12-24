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
      entries.flat_map { |entry| parse_entry(entry, data) }
    end

    def send_text(conversation:, text:, external_message_id: nil, comment_id: nil)
      message_id = external_message_id.presence || "ig-#{SecureRandom.uuid}"
      return delivery_success(message_id) if stub_delivery?(:instagram)

      token = credential(:instagram_access_token)
      instagram_user_id = credential(:instagram_user_id)
      return delivery_failure("Instagram credentials not configured") if token.blank?
      return delivery_failure("Instagram account not configured") if comment_id.blank? && instagram_user_id.blank?

      response = if comment_id.present?
        post_json(
          "#{graph_base_url}/#{comment_id}/replies",
          body: { message: text },
          headers: { "Authorization" => "Bearer #{token}" }
        )
      else
        post_json(
          "#{graph_base_url}/#{instagram_user_id}/messages",
          body: { recipient: { id: conversation.external_user_id }, message: { text: text } },
          headers: { "Authorization" => "Bearer #{token}" }
        )
      end
      delivery_success(response["message_id"].presence || response["id"].presence || message_id)
    rescue Errors::DeliveryError => e
      delivery_failure(e.message)
    end

    def send_media(conversation:, media_url:, text: nil, external_message_id: nil, comment_id: nil)
      return send_text(conversation: conversation, text: text.presence || media_url,
                       external_message_id: external_message_id, comment_id: comment_id) if comment_id.present?

      message_id = external_message_id.presence || "ig-#{SecureRandom.uuid}"
      return delivery_success(message_id) if stub_delivery?(:instagram)

      token = credential(:instagram_access_token)
      instagram_user_id = credential(:instagram_user_id)
      return delivery_failure("Instagram credentials not configured") if token.blank? || instagram_user_id.blank?

      response = post_json(
        "#{graph_base_url}/#{instagram_user_id}/messages",
        body: {
          recipient: { id: conversation.external_user_id },
          message: { attachment: { type: media_type(media_url), payload: { url: media_url } } }
        },
        headers: { "Authorization" => "Bearer #{token}" }
      )
      delivery_success(response["message_id"].presence || response["id"].presence || message_id)
    rescue Errors::DeliveryError => e
      delivery_failure(e.message)
    end

    private

    def parse_entry(entry, raw_payload)
      direct_events = entry["messaging"].is_a?(Array) ? entry["messaging"] : [ entry ]
      direct = direct_events.filter_map { |event| build_inbound(event, raw_payload) }
      changes = entry["changes"].is_a?(Array) ? entry["changes"] : []
      direct + changes.filter_map { |change| build_comment(change, raw_payload) }
    end

    def build_inbound(event, raw_payload)
      message = event["message"]
      return if !message.is_a?(Hash) || message["is_echo"]

      sender = event["sender"].is_a?(Hash) ? event["sender"] : {}
      sender_id = sender["id"].presence || event["external_user_id"].presence ||
                  event["sender_id"].presence || event["from"].presence
      body = inbound_text(message)
      media_url = event["media_url"].presence || message["media_url"].presence ||
                  message.dig("attachment", "payload", "url").presence
      return if sender_id.blank? || (body.blank? && media_url.blank?)

      instagram_media_id = event["instagram_media_id"].presence ||
                    message.dig("reply_to", "story", "id").presence
      comment_id = event["comment_id"].presence

      InboundMessage.new(
        channel: "instagram",
        external_user_id: sender_id,
        customer_name: sender["name"].presence || event["customer_name"].presence || event["sender_name"],
        external_message_id: message["mid"].presence || message["id"].presence || event["external_message_id"],
        text: body,
        media_url: media_url,
        instagram_media_id: instagram_media_id,
        comment_id: comment_id,
        sku: event["sku"].presence || message["sku"].presence,
        raw_payload: raw_payload,
        received_at: parse_timestamp(event["timestamp"] || message["timestamp"]),
        handoff_requested: event["handoff_requested"] || message["handoff_requested"] ||
          event.dig("metadata", "handoff_requested"),
        metadata: { "raw_event_type" => "instagram_direct" }.merge(event["metadata"].is_a?(Hash) ? event["metadata"] : {})
      )
    end

    def build_comment(change, raw_payload)
      value = change["value"].is_a?(Hash) ? change["value"] : change
      return unless change["field"].to_s == "comments" || (value["from"].is_a?(Hash) && value["id"].present?)

      sender = value["from"].is_a?(Hash) ? value["from"] : {}
      external_user_id = sender["id"].presence || value["external_user_id"].presence || value["from_id"].presence
      comment_id = value["id"].presence || change["comment_id"].presence || value["comment_id"].presence
      text = value["text"].presence || value["message"].presence || change["text"].presence
      return if external_user_id.blank? || comment_id.blank? || text.blank?

      InboundMessage.new(
        channel: "instagram",
        external_user_id: external_user_id,
        customer_name: sender["username"].presence || sender["name"].presence || value["customer_name"],
        external_message_id: comment_id,
        text: text,
        media_url: value["media_url"],
        instagram_media_id: value.dig("media", "id").presence || value["instagram_media_id"].presence || change["instagram_media_id"],
        comment_id: comment_id,
        sku: value["sku"].presence || change["sku"].presence,
        raw_payload: raw_payload,
        received_at: parse_timestamp(value["timestamp"] || change["timestamp"]),
        handoff_requested: value["handoff_requested"] || change["handoff_requested"],
        metadata: { "raw_event_type" => "instagram_comment" }.merge(value["metadata"].is_a?(Hash) ? value["metadata"] : {})
      )
    end

    def inbound_text(message)
      message["text"].presence || message["body"].presence ||
        message.dig("attachment", "payload", "title").presence || ""
    end

    def media_type(media_url)
      media_url.to_s.match?(/\.(mp4|mov|reel)(\?|$)/i) ? "video" : "image"
    end

    def graph_base_url
      ENV.fetch("INSTAGRAM_GRAPH_BASE_URL", DEFAULT_GRAPH_BASE_URL).delete_suffix("/")
    end
  end
end
