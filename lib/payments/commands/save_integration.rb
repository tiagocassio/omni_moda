# frozen_string_literal: true

module Payments
  module Commands
    class SaveIntegration < ApplicationCommand
      Result = Data.define(:success, :integration, :error)

      def initialize(provider:, active: nil, settings: nil, credentials: nil)
        @provider = provider.to_s.strip.downcase
        @active = active
        @settings = settings
        @credentials = credentials
      end

      def call
        integration = PaymentIntegration.find_or_initialize_by(provider: @provider)
        created = integration.new_record?
        result = nil
        write_transaction do
          integration.active = @active unless @active.nil?
          integration.active = false if integration.active.nil?
          integration.settings = integration.settings_data.merge(@settings.to_h) unless @settings.nil?
          if @credentials.is_a?(Hash)
            integration.credentials = integration.credentials.merge(@credentials.to_h.deep_stringify_keys)
          end
          if integration.save
            record_event(integration, created: created)
            result = Result.new(success: true, integration: integration, error: nil)
          else
            result = Result.new(success: false, integration: integration,
                              error: integration.errors.full_messages.join(", "))
          end
        end
        result
      end

      private

      def record_event(integration, created:)
        CommandBus.dispatch(
          RecordGlobalPlatformEvent,
          event_type: OmniModa::KafkaTopics::PAYMENT_INTEGRATION_UPDATED_EVENT,
          aggregate_type: "PaymentIntegration",
          aggregate_id: integration.id,
          payload: {
            integration_id: integration.id,
            provider: integration.provider,
            active: integration.active,
            created: created,
            settings_keys: integration.settings_data.keys.sort,
            credential_keys: integration.credentials.keys.sort
          }
        )
      end
    end
  end
end
