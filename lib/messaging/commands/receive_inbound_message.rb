# frozen_string_literal: true

module Messaging
  module Commands
    class ReceiveInboundMessage < ApplicationCommand
      Result = Data.define(:success, :conversation, :message, :created_conversation, :created_message)

      def initialize(inbound:, tenant: nil, branch: nil)
        @inbound = inbound
        @tenant = tenant
        @branch = branch
      end

      def call
        tenant = resolve_tenant
        branch = resolve_branch(tenant)
        inbound = @inbound

        existing = find_existing_message(tenant, inbound)
        if existing
          return Result.new(
            success: true,
            conversation: existing.conversation,
            message: existing,
            created_conversation: false,
            created_message: false
          )
        end

        success = true
        conversation = nil
        message = nil
        created_conversation = false
        created_message = false

        write_transaction do
          conversation = find_or_build_conversation(tenant, branch, inbound)
          if conversation.new_record?
            unless conversation.save
              success = false
              raise ActiveRecord::Rollback
            end
            created_conversation = true
            record_event(
              conversation,
              OmniModa::KafkaTopics::CONVERSATION_OPENED_EVENT,
              "Conversation",
              conversation.id,
              event_payload(conversation, nil)
            )
          end

          message = build_message(tenant, conversation, inbound)
          unless message.save
            success = false
            raise ActiveRecord::Rollback
          end
          created_message = true
          update_conversation_after_inbound!(conversation, inbound)
          record_event(
            conversation,
            OmniModa::KafkaTopics::MESSAGE_RECEIVED_EVENT,
            "Message",
            message.id,
            event_payload(conversation, message)
          )
          request_handoff!(conversation, inbound, message) if handoff_requested?(inbound)
        end

        unless success
          return Result.new(
            success: false,
            conversation: conversation,
            message: message,
            created_conversation: false,
            created_message: false
          )
        end

        broadcast_message(conversation, message) if created_message
        Ai::HandleIncomingMessageService.call(conversation: conversation, message: message) if created_message

        Result.new(
          success: true,
          conversation: conversation,
          message: message,
          created_conversation: created_conversation,
          created_message: created_message
        )
      rescue ActiveRecord::RecordNotUnique
        existing = find_existing_message(@tenant || Current.tenant, @inbound)
        raise unless existing

        Result.new(
          success: true,
          conversation: existing.conversation,
          message: existing,
          created_conversation: false,
          created_message: false
        )
      end

      private

      def resolve_tenant
        @tenant || Current.tenant || Tenant.find(OmniModa::TenantContext.current_or_raise!.tenant_id)
      end

      def resolve_branch(tenant)
        branch = @branch || Current.branch
        branch ||= OmniModa::TenantContext.with(tenant) { tenant.headquarters_branch }
        raise ArgumentError, "a branch is required for the conversation" if branch.nil?
        raise ArgumentError, "branch does not belong to tenant" if branch.tenant_id != tenant.id

        branch
      end

      def find_existing_message(tenant, inbound)
        return if tenant.nil? || inbound.external_message_id.blank?

        OmniModa::TenantContext.with(tenant) do
          Message.find_by(tenant_id: tenant.id, external_message_id: inbound.external_message_id)
        end
      end

      def find_or_build_conversation(tenant, branch, inbound)
        conversation = Conversation.find_by(
          tenant_id: tenant.id,
          channel: inbound.channel,
          external_user_id: inbound.external_user_id
        )
        return conversation if conversation

        conversation = Conversation.new(
          tenant: tenant,
          branch: branch,
          channel: inbound.channel,
          status: "open",
          external_user_id: inbound.external_user_id,
          customer_name: inbound.customer_name,
          instagram_media_id: inbound.instagram_media_id,
          opt_in_try_on_at: opt_in_try_on_at(inbound),
          last_message_at: inbound.received_at,
          last_message_preview: preview_for(inbound),
          unread_count: 0
        )
        assign_product_variant(conversation, inbound.sku, tenant, branch)
        conversation
      end

      def assign_product_variant(conversation, sku, tenant, branch)
        return if sku.blank?

        variant = ProductVariant.find_by(tenant_id: tenant.id, branch_id: branch.id, sku: sku)
        return if variant.nil?

        conversation.product_variant = variant
        conversation.product = variant.product
      end

      def build_message(tenant, conversation, inbound)
        Message.new(
          tenant: tenant,
          branch: conversation.branch,
          conversation: conversation,
          direction: "inbound",
          status: "received",
          content: inbound.text.presence || "",
          media_url: inbound.media_url,
          external_message_id: inbound.external_message_id,
          sender_name: inbound.customer_name,
          metadata: message_metadata(inbound),
          received_at: inbound.received_at
        )
      end

      def message_metadata(inbound)
        metadata = inbound.metadata.to_h.deep_stringify_keys
        metadata["instagram_media_id"] ||= inbound.instagram_media_id if inbound.instagram_media_id.present?
        metadata["sku"] ||= inbound.sku if inbound.sku.present?
        metadata["comment_id"] ||= inbound.comment_id if inbound.comment_id.present?
        metadata["raw_event_type"] ||= raw_event_type(inbound)
        metadata.compact
      end

      def raw_event_type(inbound)
        inbound.metadata["raw_event_type"].presence ||
          inbound.raw_payload["object"].presence ||
          inbound.raw_payload["event"].presence ||
          "#{inbound.channel}_inbound"
      end

      def update_conversation_after_inbound!(conversation, inbound)
        conversation.update!(
          last_message_at: inbound.received_at || Time.current,
          last_message_preview: preview_for(inbound),
          unread_count: conversation.unread_count + 1,
          customer_name: conversation.customer_name.presence || inbound.customer_name,
          instagram_media_id: conversation.instagram_media_id.presence || inbound.instagram_media_id,
          opt_in_try_on_at: conversation.opt_in_try_on_at.presence || opt_in_try_on_at(inbound)
        )
      end

      def request_handoff!(conversation, inbound, message)
        was_handoff = conversation.handoff?
        conversation.update!(status: "handoff") unless was_handoff
        return if was_handoff

        record_event(
          conversation,
          OmniModa::KafkaTopics::CONVERSATION_HANDOFF_REQUESTED_EVENT,
          "Conversation",
          conversation.id,
          event_payload(conversation, message)
        )
      end

      def handoff_requested?(inbound)
        inbound.handoff_requested? ||
          inbound.metadata["handoff_requested"] ||
          inbound.metadata[:handoff_requested]
      end

      def opt_in_try_on_at(inbound)
        raw = inbound.metadata["opt_in_try_on_at"] || inbound.metadata[:opt_in_try_on_at] ||
              inbound.raw_payload["opt_in_try_on_at"]
        return if raw.blank?
        return raw if raw.is_a?(Time) || raw.is_a?(ActiveSupport::TimeWithZone)

        Time.zone.parse(raw.to_s)
      rescue ArgumentError
        nil
      end

      def event_payload(conversation, message)
        {
          conversation_id: conversation.id,
          branch_id: conversation.branch_id,
          channel: conversation.channel,
          status: conversation.status,
          external_user_id: conversation.external_user_id,
          customer_name: conversation.customer_name,
          product_variant_id: conversation.product_variant_id,
          message_id: message&.id,
          content: message&.content,
          media_url: message&.media_url,
          sku: message&.metadata&.dig("sku"),
          instagram_media_id: message&.metadata&.dig("instagram_media_id")
        }.compact
      end

      def record_event(conversation, event_type, aggregate_type, aggregate_id, payload)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: event_type,
          aggregate_type: aggregate_type,
          aggregate_id: aggregate_id,
          payload: payload,
          branch_id: conversation.branch_id
        )
      end

      def broadcast_message(conversation, message)
        Turbo::StreamsChannel.broadcast_append_to(
          conversation,
          target: "conversation_messages",
          partial: "admin/conversations/message",
          locals: { message: message }
        )
      end

      def preview_for(inbound)
        text = inbound.text.to_s.squish
        return text.truncate(160) if text.present?

        I18n.t("admin.conversations.index.media_preview")
      end
    end
  end
end
