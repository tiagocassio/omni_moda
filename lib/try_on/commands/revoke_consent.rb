# frozen_string_literal: true

module TryOn
  module Commands
    class RevokeConsent < ApplicationCommand
      Result = Data.define(:success, :consent, :error)

      def initialize(consent: nil, try_on_consent: nil, consent_id: nil, tenant: nil, branch: nil,
                     conversation: nil, channel: nil, external_user_id: nil, revoked_at: nil)
        @consent = consent || try_on_consent
        @consent_id = consent_id || @consent&.id
        @tenant = tenant
        @branch = branch
        @conversation = conversation
        @channel = channel.to_s.strip.presence
        @external_user_id = external_user_id.to_s.strip.presence
        @revoked_at = revoked_at || Time.current
      end

      def call
        result = nil
        write_transaction do
          result = revoke_consent
        end
        result
      rescue ActiveRecord::RecordInvalid, ActiveRecord::StatementInvalid => e
        Result.new(success: false, consent: @consent, error: e.message)
      end

      private

      def revoke_consent
        consent = find_consent
        return Result.new(success: false, consent: nil, error: "consent not found") if consent.nil?

        if consent.revoked_at.present?
          sync_conversation(consent)
          return Result.new(success: true, consent: consent, error: nil)
        end

        consent.update!(revoked_at: @revoked_at)
        sync_conversation(consent)
        record_revoked_event(consent)
        Result.new(success: true, consent: consent, error: nil)
      end

      def find_consent
        if @consent_id.present?
          consent = TryOnConsent.lock.find_by(id: @consent_id)
          return consent if consent
        end
        return nil if @consent_id.present? && @consent.nil? && @conversation.nil? && @external_user_id.nil?

        scope = TryOnConsent.lock
        scope = scope.where(tenant_id: @tenant.id) if @tenant
        scope = scope.where(branch_id: @branch.id) if @branch
        scope = scope.where(channel: @channel) if @channel
        scope = scope.where(conversation_id: @conversation.id) if @conversation
        scope = scope.where(external_user_id: @external_user_id) if @external_user_id
        scope = scope.where(external_user_id: @conversation.external_user_id) if @conversation && @external_user_id.nil?
        scope.recent.first
      end

      def sync_conversation(consent)
        conversation = @conversation || consent.conversation
        return if conversation.nil?

        conversation.update!(opt_in_try_on_at: nil)
      end

      def record_revoked_event(consent)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::TRY_ON_CONSENT_REVOKED_EVENT,
          aggregate_type: "TryOnConsent",
          aggregate_id: consent.id,
          payload: {
            consent_id: consent.id,
            branch_id: consent.branch_id,
            conversation_id: consent.conversation_id,
            channel: consent.channel,
            consent_version: consent.consent_version,
            granted_at: consent.granted_at&.iso8601,
            revoked_at: consent.revoked_at&.iso8601
          }.compact,
          branch_id: consent.branch_id
        )
      end
    end
  end
end
