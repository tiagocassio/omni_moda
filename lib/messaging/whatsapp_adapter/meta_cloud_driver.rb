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
        entries.flat_map { |entry| parse_entry(entry, data) }
      end

      def send_text(conversation:, text:, external_message_id: nil, comment_id: nil)
        message_id = external_message_id.presence || "meta-#{SecureRandom.uuid}"
        return delivery_success(message_id) if stub_delivery?(:whatsapp)

        token = credential(:whatsapp_access_token)
        phone_number_id = credential(:whatsapp_phone_number_id)
        return delivery_failure("WhatsApp Cloud credentials not configured") if token.blank? || phone_number_id.blank?

        response = post_json(
          "#{graph_base_url}/#{phone_number_id}/messages",
          body: {
            messaging_product: "whatsapp",
            to: conversation.external_user_id,
            type: "text",
            text: { body: text }
          },
          headers: { "Authorization" => "Bearer #{token}" }
        )
        delivery_success(response.dig("messages", 0, "id").presence || message_id)
      rescue Errors::DeliveryError => e
        delivery_failure(e.message)
      end

      def send_media(conversation:, media_url:, text: nil, external_message_id: nil, comment_id: nil)
        message_id = external_message_id.presence || "meta-#{SecureRandom.uuid}"
        return delivery_success(message_id) if stub_delivery?(:whatsapp)

        token = credential(:whatsapp_access_token)
        phone_number_id = credential(:whatsapp_phone_number_id)
        return delivery_failure("WhatsApp Cloud credentials not configured") if token.blank? || phone_number_id.blank?

        kind = media_type(media_url)
        payload = {
          messaging_product: "whatsapp",
          to: conversation.external_user_id,
          type: kind,
          kind => { link: media_url }
        }
        payload[:caption] = text if text.present?
        response = post_json(
          "#{graph_base_url}/#{phone_number_id}/messages",
          body: payload,
          headers: { "Authorization" => "Bearer #{token}" }
        )
        delivery_success(response.dig("messages", 0, "id").presence || message_id)
      rescue Errors::DeliveryError => e
        delivery_failure(e.message)
      end

      private

      def parse_entry(entry, raw_payload)
        return [ build_normalized_inbound(entry, raw_payload) ].compact if entry["messages"].nil? && entry["changes"].nil?

        changes = entry["changes"].is_a?(Array) ? entry["changes"] : [ entry ]
        changes.flat_map { |change| parse_change(change, raw_payload) }
      end

      def parse_change(change, raw_payload)
        value = change["value"].is_a?(Hash) ? change["value"] : change
        contacts = Array(value["contacts"]).index_by { |contact| contact["wa_id"].to_s }
        messages = value["messages"].is_a?(Array) ? value["messages"] : []

        messages.filter_map do |message|
          sender_id = message["from"].presence || message["wa_id"].presence
          text = inbound_text(message)
          media_url = inbound_media_url(message)
          next if sender_id.blank? || (text.blank? && media_url.blank?)

          InboundMessage.new(
            channel: "whatsapp",
            external_user_id: sender_id,
            customer_name: contacts.dig(sender_id, "profile", "name").presence || message["customer_name"].presence,
            external_message_id: message["id"].presence || message["message_id"],
            text: text,
            media_url: media_url,
            instagram_media_id: message["instagram_media_id"],
            comment_id: message["comment_id"],
            sku: message["sku"],
            raw_payload: raw_payload,
            received_at: parse_timestamp(message["timestamp"]),
            handoff_requested: message["handoff_requested"] || value.dig("metadata", "handoff_requested"),
            metadata: { "raw_event_type" => "whatsapp_meta" }.merge(
              message["metadata"].is_a?(Hash) ? message["metadata"] : {}
            )
          )
        end
      end

      def build_normalized_inbound(entry, raw_payload)
        sender_id = entry["external_user_id"].presence || entry["from"].presence ||
                    entry["sender_id"].presence || entry["phone"].presence
        text = entry["text"].presence || entry["body"].presence
        media_url = entry["media_url"].presence
        return if sender_id.blank? || (text.blank? && media_url.blank?)

        InboundMessage.new(
          channel: "whatsapp",
          external_user_id: sender_id,
          customer_name: entry["customer_name"].presence || entry["sender_name"],
          external_message_id: entry["external_message_id"].presence || entry["id"].presence || entry["message_id"],
          text: text,
          media_url: media_url,
          instagram_media_id: entry["instagram_media_id"],
          comment_id: entry["comment_id"],
          sku: entry["sku"],
          raw_payload: raw_payload,
          received_at: parse_timestamp(entry["timestamp"]),
          handoff_requested: entry["handoff_requested"],
          metadata: { "raw_event_type" => "whatsapp_meta" }.merge(
            entry["metadata"].is_a?(Hash) ? entry["metadata"] : {}
          )
        )
      end

      def inbound_text(message)
        message.dig("text", "body").presence ||
          message.dig("button", "text").presence ||
          message.dig("interactive", "button_reply", "title").presence ||
          message["body"].presence
      end

      def inbound_media_url(message)
        message.dig("image", "link").presence ||
          message.dig("document", "link").presence ||
          message.dig("video", "link").presence ||
          message["media_url"].presence
      end

      def media_type(media_url)
        media_url.to_s.match?(/\.(mp4|mov)(\?|$)/i) ? "video" : "image"
      end

      def graph_base_url
        ENV.fetch("WHATSAPP_GRAPH_BASE_URL", DEFAULT_GRAPH_BASE_URL).delete_suffix("/")
      end
    end
  end
end
