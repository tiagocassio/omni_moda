# frozen_string_literal: true

module Messaging
  class WhatsappAdapter < BaseAdapter
    def channel
      "whatsapp"
    end

    def parse_webhook(payload)
      driver.parse_webhook(payload)
    end

    def send_text(conversation:, text:, external_message_id: nil, comment_id: nil)
      driver.send_text(
        conversation: conversation,
        text: text,
        external_message_id: external_message_id,
        comment_id: comment_id
      )
    end

    def send_media(conversation:, media_url:, text: nil, external_message_id: nil, comment_id: nil)
      driver.send_media(
        conversation: conversation,
        media_url: media_url,
        text: text,
        external_message_id: external_message_id,
        comment_id: comment_id
      )
    end

    def driver
      @driver ||= build_driver
    end

    private

    def build_driver
      driver_name = @driver_override.presence || tenant.whatsapp_driver.presence || "wuzapi"
      case driver_name.to_s
      when "wuzapi"
        Messaging::WhatsappAdapter::WuzapiDriver.new(tenant: tenant, branch: branch)
      when "meta_cloud"
        Messaging::WhatsappAdapter::MetaCloudDriver.new(tenant: tenant, branch: branch)
      else
        raise Errors::InvalidAdapterError, "Unknown WhatsApp driver: #{driver_name.inspect}"
      end
    end
  end
end
