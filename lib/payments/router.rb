# frozen_string_literal: true

module Payments
  class Router
    Route = Data.define(:integration, :provider) do
      def integration_id
        integration&.id
      end
    end

    class << self
      def ordered_routes(payment_method:, provider_override: nil)
        method = payment_method.to_s.strip.downcase
        if provider_override.present?
          provider = provider_override.to_s.strip.downcase
          raise Payments::PixProvider::ConfigurationError, "Unsupported payment provider: #{provider}" unless Payments::Providers::Registry.provider?(provider)

          integration = PaymentIntegration.active.find_by(provider: provider)
          return [ Route.new(integration: integration, provider: provider) ]
        end

        routes = PaymentRoute.ordered_for(method).map do |route|
          Route.new(integration: route.payment_integration, provider: route.payment_integration.provider)
        end
        return routes if routes.any?
        return [] if Rails.env.production?
        return [] if PaymentRoute.exists? || PaymentIntegration.active.exists?

        [ Route.new(integration: PaymentIntegration.active.find_by(provider: "stub"), provider: "stub") ]
      end
    end
  end
end
