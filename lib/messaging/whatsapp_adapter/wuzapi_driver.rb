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
        entries.filter_map { |entry| build_inbound(entry) }
      end

      def send_message(conversation:, body:, external_message_id: nil)
        message_id = external_message_id.presence || "wuzapi-#{SecureRandom.uuid}"
        token = credential(:whatsapp_access_token)
        return delivery_success(message_id) if stub_delivery? || token.blank?

        response = post_json(
          "#{base_url}/chat/send/text",
          body: { Phone: conversation.contact_external_id, Body: body, Id: message_id },
          headers: { "token" => token }
        )
        delivery_success(response["id"].presence || response.dig("data", "id").presence || message_id)
      rescue Errors::DeliveryError => e
        delivery_failure(e.message)
      end

      private

      def build_inbound(entry)
        return if entry["event"].present? && entry["event"].to_s.downcase != "message"

        data = entry["data"].is_a?(Hash) ? entry["data"] : entry
        info = data["Info"].is_a?(Hash) ? data["Info"] : {}
        message = data["Message"].is_a?(Hash) ? data["Message"] : {}
        body = message["conversation"].presence ||
               message.dig("extendedTextMessage", "text").presence ||
               data["body"].presence || data["text"].presence
        sender = info["Sender"].presence || data["sender"].presence || data["from"].presence
        thread_id = info["Chat"].presence || data["chat"].presence || sender
        return if sender.blank? || thread_id.blank? || body.blank?

        InboundMessage.new(
          channel: "whatsapp",
          external_thread_id: thread_id,
          external_message_id: info["ID"].presence || data["id"].presence || data["message_id"].presence,
          sender_id: sender,
          sender_name: data["PushName"].presence || data["sender_name"],
          body: body,
          received_at: parse_timestamp(data["Timestamp"] || data["timestamp"]),
          sku: data["sku"],
          handoff_requested: data["handoff_requested"],
          metadata: entry["metadata"].is_a?(Hash) ? entry["metadata"] : {}
        )
      end

      def base_url
        ENV.fetch("WUZAPI_BASE_URL", DEFAULT_BASE_URL).delete_suffix("/")
      end
    end
  end
end
