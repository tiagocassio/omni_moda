# frozen_string_literal: true

module Messaging
  class WhatsappAdapter < BaseAdapter
    class MetaCloudDriver < BaseAdapter
      DEFAULT_GRAPH_BASE_URL = "https://graph.facebook.com/v23.0"

      def channel
        "whatsapp"
      end

      def parse_webhook(payload)
        data = stringify_payload(payload)
        entries = data["entry"].is_a?(Array) ? data["entry"] : [ data ]
        entries.flat_map { |entry| parse_entry(entry) }
      end

      def send_message(conversation:, body:, external_message_id: nil)
        message_id = external_message_id.presence || "meta-#{SecureRandom.uuid}"
        token = credential(:whatsapp_access_token)
        phone_number_id = credential(:whatsapp_phone_number_id)
        return delivery_success(message_id) if stub_delivery? || token.blank? || phone_number_id.blank?

        response = post_json(
          "#{graph_base_url}/#{phone_number_id}/messages",
          body: {
            messaging_product: "whatsapp",
            to: conversation.contact_external_id,
            type: "text",
            text: { body: body }
          },
          headers: { "Authorization" => "Bearer #{token}" }
        )
        delivery_success(response.dig("messages", 0, "id").presence || message_id)
      rescue Errors::DeliveryError => e
        delivery_failure(e.message)
      end

      private

      def parse_entry(entry)
        return [ build_normalized_inbound(entry) ].compact if entry["messages"].nil? && entry["changes"].nil?

        changes = entry["changes"].is_a?(Array) ? entry["changes"] : [ entry ]
        changes.flat_map { |change| parse_change(change) }
      end

      def parse_change(change)
        value = change["value"].is_a?(Hash) ? change["value"] : change
        contacts = Array(value["contacts"]).index_by { |contact| contact["wa_id"].to_s }
        messages = value["messages"].is_a?(Array) ? value["messages"] : []

        messages.filter_map do |message|
          sender_id = message["from"].presence || message["wa_id"].presence
          body = inbound_body(message)
          next if sender_id.blank? || body.blank?

          InboundMessage.new(
            channel: "whatsapp",
            external_thread_id: sender_id,
            external_message_id: message["id"].presence || message["message_id"],
            sender_id: sender_id,
            sender_name: contacts.dig(sender_id, "profile", "name").presence || message["sender_name"],
            body: body,
            received_at: parse_timestamp(message["timestamp"]),
            sku: message["sku"],
            handoff_requested: message["handoff_requested"] || value.dig("metadata", "handoff_requested"),
            metadata: message["metadata"].is_a?(Hash) ? message["metadata"] : {}
          )
        end
      end

      def build_normalized_inbound(entry)
        sender_id = entry["from"].presence || entry["sender_id"].presence || entry["phone"].presence
        body = entry["body"].presence || entry["text"].presence
        return if sender_id.blank? || body.blank?

        InboundMessage.new(
          channel: "whatsapp",
          external_thread_id: entry["external_thread_id"].presence || sender_id,
          external_message_id: entry["id"].presence || entry["message_id"].presence,
          sender_id: sender_id,
          sender_name: entry["sender_name"],
          body: body,
          received_at: parse_timestamp(entry["timestamp"]),
          sku: entry["sku"],
          handoff_requested: entry["handoff_requested"],
          metadata: entry["metadata"].is_a?(Hash) ? entry["metadata"] : {}
        )
      end

      def inbound_body(message)
        message.dig("text", "body").presence ||
          message.dig("button", "text").presence ||
          message.dig("interactive", "button_reply", "title").presence ||
          message["body"].presence
      end

      def graph_base_url
        ENV.fetch("WHATSAPP_GRAPH_BASE_URL", DEFAULT_GRAPH_BASE_URL).delete_suffix("/")
      end
    end
  end
end
