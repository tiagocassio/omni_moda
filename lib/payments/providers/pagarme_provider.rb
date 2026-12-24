# frozen_string_literal: true

module Payments
  module Providers
    # Pagar.me adapter slot. The registry exposes Pix/Boleto/Card capability and the
    # routing/failover pipeline can select it, but the provider API contract is not
    # implemented in this repository yet. It fails fast instead of faking a charge.
    class PagarmeProvider
      def self.webhook_authorized?(integration:, raw_body:, headers:, params: {})
        false
      end

      def initialize(integration: nil, tenant: nil, branch: nil)
        @integration = integration
        @tenant = tenant
        @branch = branch
      end

      def create_pix_charge(order:, customer: nil, expires_at: nil, amount_cents: nil)
        raise Payments::PixProvider::ConfigurationError, "Pagar.me adapter is not implemented yet"
      end

      def inspect
        "#<#{self.class.name} integration_id=#{@integration&.id} configured=#{@integration.present?}>"
      end
    end
  end
end
