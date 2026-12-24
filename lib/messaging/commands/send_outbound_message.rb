# frozen_string_literal: true

module Messaging
  module Commands
    class SendOutboundMessage < ApplicationCommand
      Result = Data.define(:success, :conversation, :message, :error)

      def initialize(conversation:, body:, sender_name: nil)
        @conversation = conversation
        @body = body
        @sender_name = sender_name
      end

      def call
        body = @body.to_s.strip
        message = nil
        saved = false

        write_transaction do
          message = Message.new(
            tenant: @conversation.tenant,
            branch: @conversation.branch,
            conversation: @conversation,
            direction: "outbound",
            status: "queued",
            body: body,
            sender_name: @sender_name
          )
          saved = message.save
          raise ActiveRecord::Rollback unless saved
        end

        unless saved
          return Result.new(success: false, conversation: @conversation,
                            message: message, error: message.errors.full_messages.to_sentence)
        end

        delivery = Messaging::AdapterFactory.for_conversation(@conversation)
          .send_message(conversation: @conversation, body: body, external_message_id: message.external_message_id)

        if delivery.success
          mark_sent!(message, delivery, body)
          Result.new(success: true, conversation: @conversation, message: message, error: nil)
        else
          mark_failed!(message, delivery.error)
          Result.new(success: false, conversation: @conversation, message: message, error: delivery.error)
        end
      end

      private

      def mark_sent!(message, delivery, body)
        write_transaction do
          message.update!(
            status: "sent",
            sent_at: Time.current,
            external_message_id: delivery.external_message_id,
            error_message: nil
          )
          @conversation.update!(
            last_message_at: message.sent_at,
            last_message_preview: body.to_s.squish.truncate(160),
            unread_count: 0
          )
          CommandBus.dispatch(
            RecordDomainEvent,
            event_type: OmniModa::KafkaTopics::MESSAGE_SENT_EVENT,
            aggregate_type: "Message",
            aggregate_id: message.id,
            payload: {
              conversation_id: @conversation.id,
              branch_id: @conversation.branch_id,
              channel: @conversation.channel,
              message_id: message.id,
              external_message_id: message.external_message_id
            },
            branch_id: @conversation.branch_id
          )
        end
      end

      def mark_failed!(message, error)
        write_transaction do
          message.update!(status: "failed", error_message: error.to_s.presence || "Delivery failed")
        end
      end
    end
  end
end
