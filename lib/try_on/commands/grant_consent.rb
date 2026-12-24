# frozen_string_literal: true

require "digest"

module TryOn
  module Commands
    class GrantConsent < ApplicationCommand
      Result = Data.define(:success, :consent, :error)

      DEFAULT_CONSENT_DAYS = 365

      def initialize(tenant: nil, branch: nil, conversation: nil, channel: nil, external_user_id: nil,
                     consent_version: nil, granted_at: nil, expires_at: nil, ip_hash: nil,
                     user_agent_hash: nil, ip: nil, user_agent: nil, metadata: {})
        @conversation = conversation
        @tenant = tenant || conversation&.tenant || Current.tenant
        @branch = branch || conversation&.branch || Current.branch
        @channel = (channel.presence || conversation&.channel.presence || "storefront").to_s.strip
        @external_user_id = (external_user_id.presence || conversation&.external_user_id).to_s.strip.presence
        @consent_version = (consent_version.presence || ENV.fetch("TRY_ON_CONSENT_VERSION", "1.0")).to_s.strip
        @granted_at = granted_at || Time.current
        @expires_at = expires_at || (@granted_at + ENV.fetch("TRY_ON_CONSENT_DAYS", DEFAULT_CONSENT_DAYS).to_i.days)
        @ip_hash = ip_hash.presence || hash_value(ip)
        @user_agent_hash = user_agent_hash.presence || hash_value(user_agent)
        @metadata = metadata.to_h.deep_stringify_keys
      end

      def call
        error = validate_inputs
        return Result.new(success: false, consent: nil, error: error) if error

        result = nil
        write_transaction do
          result = persist_consent
        end
        result
      rescue ActiveRecord::RecordInvalid, ActiveRecord::StatementInvalid => e
        Result.new(success: false, consent: nil, error: e.message)
      end

      private

      def validate_inputs
        return "tenant is required" if @tenant.nil?
        return "branch is required" unless branch.present?
        return "external user id is required" if @external_user_id.blank?
        return "consent version is required" if @consent_version.blank?
        return "invalid consent channel" unless TryOnConsent::CHANNELS.include?(@channel)

        nil
      end

      def branch
        @branch ||= @tenant&.headquarters_branch
      end

      def persist_consent
        existing = TryOnConsent.active
          .where(tenant_id: @tenant.id, branch_id: branch.id, channel: @channel, external_user_id: @external_user_id)
          .recent.first
        consent =
          if existing
            existing.lock!
            existing.update!(
              conversation: @conversation || existing.conversation,
              consent_version: @consent_version,
              granted_at: @granted_at,
              revoked_at: nil,
              expires_at: @expires_at,
              ip_hash: @ip_hash,
              user_agent_hash: @user_agent_hash,
              metadata: existing.metadata.to_h.merge(@metadata)
            )
            existing
          else
            TryOnConsent.create!(
              tenant: @tenant,
              branch: branch,
              conversation: @conversation,
              channel: @channel,
              external_user_id: @external_user_id,
              consent_version: @consent_version,
              granted_at: @granted_at,
              expires_at: @expires_at,
              ip_hash: @ip_hash,
              user_agent_hash: @user_agent_hash,
              metadata: @metadata
            )
          end

        sync_conversation(consent, @granted_at)
        record_granted_event(consent)
        Result.new(success: true, consent: consent, error: nil)
      end

      def sync_conversation(consent, timestamp)
        conversation = @conversation || consent.conversation
        return if conversation.nil?

        conversation.update!(opt_in_try_on_at: timestamp)
      end

      def record_granted_event(consent)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::TRY_ON_CONSENT_GRANTED_EVENT,
          aggregate_type: "TryOnConsent",
          aggregate_id: consent.id,
          payload: {
            consent_id: consent.id,
            branch_id: consent.branch_id,
            conversation_id: consent.conversation_id,
            channel: consent.channel,
            consent_version: consent.consent_version,
            granted_at: consent.granted_at&.iso8601,
            expires_at: consent.expires_at&.iso8601
          }.compact,
          branch_id: consent.branch_id
        )
      end

      def hash_value(value)
        raw = value.to_s.strip
        return if raw.blank?

        Digest::SHA256.hexdigest(raw)
      end
    end
  end
end
