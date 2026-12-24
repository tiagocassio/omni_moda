# frozen_string_literal: true

module Payments
  module Commands
    class SaveRoute < ApplicationCommand
      Result = Data.define(:success, :route, :error)

      def initialize(provider:, payment_method:, priority:, enabled: true)
        @provider = provider.to_s.strip.downcase
        @payment_method = payment_method.to_s.strip.downcase
        @priority = Integer(priority, exception: false)
        @enabled = enabled
      end

      def call
        integration = PaymentIntegration.find_by(provider: @provider)
        if integration.nil?
          return Result.new(success: false, route: nil, error: "payment integration not found for #{@provider}")
        end

        route = PaymentRoute.find_or_initialize_by(payment_integration: integration, payment_method: @payment_method)
        result = nil
        write_transaction do
          route.priority = @priority
          route.enabled = @enabled
          if route.save
            record_event(route)
            result = Result.new(success: true, route: route, error: nil)
          else
            result = Result.new(success: false, route: route, error: route.errors.full_messages.join(", "))
          end
        end
        result
      end

      private

      def record_event(route)
        CommandBus.dispatch(
          RecordGlobalPlatformEvent,
          event_type: OmniModa::KafkaTopics::PAYMENT_ROUTE_UPDATED_EVENT,
          aggregate_type: "PaymentRoute",
          aggregate_id: route.id,
          payload: {
            route_id: route.id,
            payment_integration_id: route.payment_integration_id,
            provider: route.payment_integration.provider,
            payment_method: route.payment_method,
            priority: route.priority,
            enabled: route.enabled
          }
        )
      end
    end
  end
end
