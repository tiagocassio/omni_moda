# frozen_string_literal: true

module Payments
  module Providers
    module Registry
      ADAPTERS = {
        "stub" => "Payments::Providers::StubProvider",
        "validapay" => "Payments::Providers::ValidapayProvider",
        "asaas" => "Payments::Providers::AsaasProvider",
        "pagarme" => "Payments::Providers::PagarmeProvider"
      }.freeze

      CAPABILITIES = {
        "stub" => %w[pix boleto card],
        "validapay" => %w[pix],
        "asaas" => %w[pix boleto],
        "pagarme" => %w[pix boleto card]
      }.freeze

      module_function

      def provider?(name)
        ADAPTERS.key?(name.to_s.strip.downcase)
      end

      def providers
        ADAPTERS.keys
      end

      def capabilities(provider)
        CAPABILITIES.fetch(provider.to_s.strip.downcase, [])
      end

      def supports?(provider, payment_method)
        method = payment_method.to_s.strip.downcase
        return false unless provider?(provider)
        return true if method == "all"

        capabilities(provider).include?(method)
      end

      def adapter_class(provider)
        name = provider.to_s.strip.downcase
        raise Payments::PixProvider::ConfigurationError, "Unsupported payment provider: #{name}" unless provider?(name)

        ADAPTERS.fetch(name).constantize
      end

      def build(integration:, tenant: nil, branch: nil, provider: nil)
        name = (provider.presence || integration&.provider).to_s.strip.downcase
        adapter_class(name).new(integration: integration, tenant: tenant, branch: branch)
      end

      def webhook_authorized?(provider:, integration:, raw_body:, headers:, params: {})
        adapter_class(provider).webhook_authorized?(
          integration: integration, raw_body: raw_body, headers: headers, params: params
        )
      end
    end
  end
end
