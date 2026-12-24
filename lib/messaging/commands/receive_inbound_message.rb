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
            record_event(conversation, OmniModa::KafkaTopics::CONVERSATION_OPENED_EVENT, "Conversation",
                         conversation.id, event_payload(conversation, nil))
          end

          message = find_or_build_message(tenant, branch, conversation, inbound)
          if message.new_record?
            unless message.save
              success = false
              raise ActiveRecord::Rollback
            end
            created_message = true
            update_conversation_after_inbound!(conversation, inbound)
            record_event(conversation, OmniModa::KafkaTopics::MESSAGE_RECEIVED_EVENT, "Message", message.id,
                         event_payload(conversation, message))
            request_handoff!(conversation, inbound, message) if handoff_requested?(inbound)
          end
        end

        return Result.new(success: false, conversation: conversation, message: message,
                          created_conversation: false, created_message: false) unless success

        if created_message
          Ai::HandleIncomingMessageService.call(conversation: conversation, message: message)
        end

        Result.new(success: true, conversation: conversation, message: message,
                   created_conversation: created_conversation, created_message: created_message)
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

      def find_or_build_conversation(tenant, branch, inbound)
        conversation = Conversation.find_by(
          tenant_id: tenant.id, branch_id: branch.id,
          channel: inbound.channel, external_thread_id: inbound.external_thread_id
        )
        return conversation if conversation

        conversation = Conversation.new(
          tenant: tenant,
          branch: branch,
          channel: inbound.channel,
          status: "open",
          external_thread_id: inbound.external_thread_id,
          contact_external_id: inbound.sender_id.presence || inbound.external_thread_id,
          contact_name: inbound.sender_name,
          ig_media_id: inbound.ig_media_id,
          last_message_at: inbound.received_at,
          last_message_preview: preview(inbound.body),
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

      def find_or_build_message(tenant, branch, conversation, inbound)
        if inbound.external_message_id.present?
          existing = Message.find_by(tenant_id: tenant.id, branch_id: branch.id,
                                     external_message_id: inbound.external_message_id)
          return existing if existing
        end

        Message.new(
          tenant: tenant,
          branch: branch,
          conversation: conversation,
          direction: "inbound",
          status: "received",
          body: inbound.body,
          external_message_id: inbound.external_message_id,
          sender_name: inbound.sender_name,
          metadata: inbound.metadata,
          received_at: inbound.received_at
        )
      end

      def update_conversation_after_inbound!(conversation, inbound)
        conversation.update!(
          last_message_at: inbound.received_at || Time.current,
          last_message_preview: preview(inbound.body),
          unread_count: conversation.unread_count + 1,
          ig_media_id: conversation.ig_media_id.presence || inbound.ig_media_id
        )
      end

      def request_handoff!(conversation, inbound, message)
        conversation.update!(status: "handoff_requested") unless conversation.handoff_requested?
        record_event(conversation, OmniModa::KafkaTopics::CONVERSATION_HANDOFF_REQUESTED_EVENT, "Conversation",
                     conversation.id, event_payload(conversation, message))
      end

      def handoff_requested?(inbound)
        inbound.handoff_requested? || inbound.metadata["handoff_requested"] || inbound.metadata[:handoff_requested]
      end

      def event_payload(conversation, message)
        {
          conversation_id: conversation.id,
          branch_id: conversation.branch_id,
          channel: conversation.channel,
          status: conversation.status,
          product_variant_id: conversation.product_variant_id,
          message_id: message&.id,
          sender_name: message&.sender_name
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

      def preview(body)
        body.to_s.squish.truncate(160)
      end
    end
  end
end
