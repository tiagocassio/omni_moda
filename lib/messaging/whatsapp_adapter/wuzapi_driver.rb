# frozen_string_literal: true

module Messaging
  class WhatsappAdapter < BaseAdapter
    class WuzapiDriver < BaseAdapter
      DEFAULT_BASE_URL = "http://localhost:8081"

      def channel
        "whatsapp"
      end

      def parse_webhook(payload)
        data = stringify_payload(payload)
        entries = data.is_a?(Array) ? data : [ data ]
        entries.filter_map { |entry| build_inbound(entry, data) }
      end

      def send_text(conversation:, text:, external_message_id: nil, comment_id: nil)
        message_id = external_message_id.presence || "wuzapi-#{SecureRandom.uuid}"
        return delivery_success(message_id) if stub_delivery?(:whatsapp)

        token = wuzapi_token
        return delivery_failure("WuzAPI credentials not configured") if token.blank?

        response = post_json(
          "#{base_url}/chat/send/text",
          body: { Phone: conversation.external_user_id, Body: text, Id: message_id },
          headers: { "token" => token }
        )
        delivery_success(response["id"].presence || response.dig("data", "id").presence || message_id)
      rescue Errors::DeliveryError => e
        delivery_failure(e.message)
      end

      def send_media(conversation:, media_url:, text: nil, external_message_id: nil, comment_id: nil)
        message_id = external_message_id.presence || "wuzapi-#{SecureRandom.uuid}"
        return delivery_success(message_id) if stub_delivery?(:whatsapp)

        token = wuzapi_token
        return delivery_failure("WuzAPI credentials not configured") if token.blank?

        response = post_json(
          "#{base_url}/chat/send/image",
          body: {
            Phone: conversation.external_user_id,
            Image: media_url,
            Caption: text.to_s,
            Id: message_id
          },
          headers: { "token" => token }
        )
        delivery_success(response["id"].presence || response.dig("data", "id").presence || message_id)
      rescue Errors::DeliveryError => e
        delivery_failure(e.message)
      end

      private

      def build_inbound(entry, raw_payload)
        return if entry["event"].present? && entry["event"].to_s.downcase != "message"

        data = entry["data"].is_a?(Hash) ? entry["data"] : entry
        info = data["Info"].is_a?(Hash) ? data["Info"] : {}
        message = data["Message"].is_a?(Hash) ? data["Message"] : {}
        text = message["conversation"].presence ||
               message.dig("extendedTextMessage", "text").presence ||
               data["body"].presence || data["text"].presence
        media_url = data["media_url"].presence ||
                    message.dig("imageMessage", "url").presence ||
                    message.dig("documentMessage", "url").presence ||
                    message.dig("videoMessage", "url").presence
        sender = info["Sender"].presence || data["external_user_id"].presence ||
                 data["sender"].presence || data["from"].presence
        return if sender.blank? || (text.blank? && media_url.blank?)

        InboundMessage.new(
          channel: "whatsapp",
          external_user_id: sender,
          customer_name: data["PushName"].presence || data["customer_name"].presence || data["sender_name"],
          external_message_id: info["ID"].presence || data["id"].presence || data["message_id"].presence,
          text: text,
          media_url: media_url,
          ig_media_id: data["ig_media_id"],
          comment_id: data["comment_id"],
          sku: data["sku"],
          raw_payload: raw_payload,
          received_at: parse_timestamp(data["Timestamp"] || data["timestamp"]),
          handoff_requested: data["handoff_requested"],
          metadata: { "raw_event_type" => "whatsapp_wuzapi" }.merge(
            entry["metadata"].is_a?(Hash) ? entry["metadata"] : {}
          )
        )
      end

      def wuzapi_token
        credential(:wuzapi_token).presence || credential(:whatsapp_access_token).presence
      end

      def base_url
        credential(:wuzapi_base_url).presence ||
          ENV.fetch("WUZAPI_BASE_URL", DEFAULT_BASE_URL).delete_suffix("/")
      end
    end
  end
end
