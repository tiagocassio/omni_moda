# frozen_string_literal: true

module Messaging
  module Commands
    class UpdateHandoff < ApplicationCommand
      Result = Data.define(:success, :conversation)

      def initialize(conversation:, handoff: true, reason: nil)
        @conversation = conversation
        @handoff = handoff
        @reason = reason.to_s.strip.presence
      end

      def call
        target_status = @handoff ? "handoff" : "open"
        return Result.new(success: true, conversation: @conversation) if @conversation.status == target_status

        write_transaction do
          @conversation.update!(status: target_status)
          if @handoff
            CommandBus.dispatch(
              RecordDomainEvent,
              event_type: OmniModa::KafkaTopics::CONVERSATION_HANDOFF_REQUESTED_EVENT,
              aggregate_type: "Conversation",
              aggregate_id: @conversation.id,
              payload: {
                conversation_id: @conversation.id,
                branch_id: @conversation.branch_id,
                status: @conversation.status,
                reason: @reason
              }.compact,
              branch_id: @conversation.branch_id
            )
          end
        end

        Result.new(success: true, conversation: @conversation)
      end
    end
  end
end
