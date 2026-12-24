# frozen_string_literal: true

module Ai
  module Tools
    class RequestHumanHandoff < BaseTool
      def call
        raise Error, "a conversation is required for human handoff" if conversation.nil?

        reason = options[:reason].to_s.strip.presence || I18n.t("ai.handoff.default_reason")
        result = CommandBus.dispatch(
          Messaging::Commands::UpdateHandoff,
          conversation: conversation,
          handoff: true,
          reason: reason
        )
        raise Error, "unable to hand off conversation" unless result.success

        payload(
          success: true,
          handoff: true,
          conversation_id: result.conversation.id,
          status: result.conversation.status,
          reason: reason
        )
      end
    end
  end
end
