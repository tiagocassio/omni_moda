# frozen_string_literal: true

module Messaging
  module Commands
    class SendOutboundMessage < ApplicationCommand
      Result = Data.define(:success, :conversation, :message, :error)

      def initialize(conversation:, content: nil, body: nil, text: nil, media_url: nil,
                     sender_name: nil, metadata: nil, actor: nil, user: nil)
        @conversation = conversation
        @content = content.presence || body.presence || text.presence
        @media_url = media_url
        @sender_name = sender_name
        @metadata = metadata.to_h.deep_stringify_keys
        @actor = actor || user
      end

      def call
        authorize_reply!

        content = @content.to_s.strip
        message = nil
        saved = false

        write_transaction do
          message = Message.new(
            tenant: @conversation.tenant,
            branch: @conversation.branch,
            conversation: @conversation,
            direction: "outbound",
            status: "queued",
            content: content,
            media_url: @media_url,
            sender_name: @sender_name,
            metadata: @metadata
          )
          saved = message.save
          raise ActiveRecord::Rollback unless saved
        end

        unless saved
          return Result.new(
            success: false,
            conversation: @conversation,
            message: message,
            error: message.errors.full_messages.to_sentence
          )
        end

        delivery = deliver(message, content)
        if delivery.success
          mark_sent!(message, delivery, content)
          Result.new(success: true, conversation: @conversation, message: message, error: nil)
        else
          mark_failed!(message, delivery.error)
          Result.new(success: false, conversation: @conversation, message: message, error: delivery.error)
        end
      end

      private

      def authorize_reply!
        actor = @actor || Current.user
        return if actor.nil?

        policy = ConversationPolicy.new(actor, @conversation)
        raise Pundit::NotAuthorizedError, "not allowed to reply?" unless policy.reply?
      end

      def deliver(message, content)
        adapter = Messaging::AdapterFactory.for_conversation(@conversation)
        send_args = {
          conversation: @conversation,
          external_message_id: message.external_message_id
        }
        comment_id = reply_comment_id
        send_args[:comment_id] = comment_id if comment_id.present?

        if @media_url.present?
          send_args[:media_url] = @media_url
          send_args[:text] = content.presence
          adapter.send_media(**send_args)
        else
          send_args[:text] = content
          adapter.send_text(**send_args)
        end
      rescue Messaging::Errors::InvalidAdapterError => e
        Messaging::DeliveryResult.new(success: false, external_message_id: nil, error: e.message)
      end

      def reply_comment_id
        return unless @conversation.channel == "instagram"

        @conversation.messages.inbound.where("metadata ? 'comment_id'")
          .order(created_at: :desc).limit(1).pick(Arel.sql("metadata->>'comment_id'"))
      end

      def mark_sent!(message, delivery, content)
        write_transaction do
          message.update!(
            status: "sent",
            sent_at: Time.current,
            external_message_id: delivery.external_message_id,
            error_message: nil
          )
          @conversation.update!(
            last_message_at: message.sent_at,
            last_message_preview: preview(content),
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
              external_message_id: message.external_message_id,
              content: message.content,
              media_url: message.media_url,
              authored_by: message.metadata.to_h["authored_by"]
            }.compact,
            branch_id: @conversation.branch_id
          )
        end
      end

      def mark_failed!(message, error)
        write_transaction do
          message.update!(status: "failed", error_message: error.to_s.presence || "Delivery failed")
        end
      end

      def preview(content)
        content.to_s.squish.truncate(160).presence || I18n.t("admin.conversations.index.media_preview")
      end
    end
  end
end
