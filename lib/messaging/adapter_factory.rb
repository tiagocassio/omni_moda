# frozen_string_literal: true

module Messaging
  class AdapterFactory
    ADAPTERS = {
      "instagram" => Messaging::InstagramAdapter,
      "whatsapp" => Messaging::WhatsappAdapter
    }.freeze

    def self.for_channel(channel, tenant:, branch: nil, driver: nil)
      adapter_class = ADAPTERS.fetch(channel.to_s) do
        raise Errors::InvalidAdapterError, "Unsupported messaging channel: #{channel.inspect}"
      end
      adapter_class.new(tenant: tenant, branch: branch, driver: driver)
    end

    def self.for_conversation(conversation)
      for_channel(conversation.channel, tenant: conversation.tenant, branch: conversation.branch)
    end
  end
end
