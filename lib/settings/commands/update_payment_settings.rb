# frozen_string_literal: true

module Settings
  module Commands
    class UpdatePaymentSettings < ApplicationCommand
      Result = Data.define(:success, :tenant, :error)

      ALLOWED_ATTRIBUTES = %w[
        payment_provider validapay_client_id validapay_client_secret validapay_webhook_secret
      ].freeze
      CREDENTIAL_ATTRIBUTES = %w[
        validapay_client_id validapay_client_secret validapay_webhook_secret
      ].freeze

      def initialize(tenant:, attributes: {})
        @tenant = tenant
        @attributes = attributes.respond_to?(:to_h) ? attributes.to_h.deep_stringify_keys : {}
      end

      def call
        result = nil
        write_transaction do
          result = update_settings
        end
        result
      end

      private

      def update_settings
        @tenant.assign_attributes(normalized_attributes)
        if @tenant.save
          record_settings_event
          Result.new(success: true, tenant: @tenant, error: nil)
        else
          Result.new(success: false, tenant: @tenant, error: @tenant.errors.full_messages.to_sentence)
        end
      end

      def record_settings_event
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::TENANT_PAYMENT_SETTINGS_UPDATED_EVENT,
          aggregate_type: "Tenant",
          aggregate_id: @tenant.id,
          payload: {
            tenant_id: @tenant.id,
            payment_provider: @tenant.payment_provider,
            validapay_credentials_configured: @tenant.validapay_client_id.present? && @tenant.validapay_client_secret.present?,
            validapay_webhook_configured: @tenant.validapay_webhook_secret.present?
          }
        )
      end

      def normalized_attributes
        attrs = @attributes.slice(*ALLOWED_ATTRIBUTES).transform_values { |value| value.to_s.strip.presence }
        return attrs.except(*CREDENTIAL_ATTRIBUTES).merge(clear_credentials_attributes) if clear_credentials?

        attrs.reject { |key, value| CREDENTIAL_ATTRIBUTES.include?(key) && value.blank? }
      end

      def clear_credentials?
        ActiveModel::Type::Boolean.new.cast(@attributes["clear_validapay_credentials"])
      end

      def clear_credentials_attributes
        CREDENTIAL_ATTRIBUTES.index_with(nil)
      end
    end
  end
end
