# frozen_string_literal: true

module Payments
  # Compatibility facade for the payment provider router. Provider selection is
  # global (payment_integrations/payment_routes); callers pass tenant/branch only
  # for attempt isolation and receiving configuration.
  class PixProvider
    Result = Data.define(
      :success, :provider, :external_reference, :transaction_id, :qr_code_payload, :qr_code_url, :expires_at,
      :raw_payload, :error
    ) do
      def amount_cents
        raw_payload.is_a?(Hash) ? raw_payload["amount_cents"] : nil
      end
    end

    class Error < StandardError; end
    class ConfigurationError < Error; end
    class ProviderError < Error; end

    class ApiError < ProviderError
      attr_reader :status, :code, :ambiguous

      def initialize(message, status: nil, code: nil, ambiguous: false)
        @status = status
        @code = code
        @ambiguous = ambiguous
        super(message)
      end
    end

    class WebhookSignatureError < Error; end

    attr_reader :tenant, :branch, :provider

    class << self
      def for(tenant:, branch: nil, provider: nil)
        new(tenant: tenant, branch: branch, provider: provider)
      end

      def create_payment(order:, tenant: nil, branch: nil, provider: nil, expires_at: nil, amount_cents: nil,
                         customer: nil)
        tenant ||= order&.tenant
        branch ||= order&.branch
        self.for(tenant: tenant, branch: branch, provider: provider).create_payment(
          order: order,
          customer: customer,
          expires_at: expires_at,
          amount_cents: amount_cents
        )
      end

      def webhook_authorized?(provider:, integration:, raw_body:, headers:, params: {})
        Payments::Providers::Registry.webhook_authorized?(
          provider: provider,
          integration: integration,
          raw_body: raw_body,
          headers: headers,
          params: params
        )
      end

      def paid_webhook_payload?(payload)
        data = payload.is_a?(Hash) ? payload : {}
        event = data["event"].to_s.downcase.presence
        if event.present?
          return %w[payment.success payment.received payment.paid payment.approved].include?(event)
        end

        status = (data["status"] || data.dig("payment", "status")).to_s.downcase
        return true if %w[paid approved confirmed received succeeded payment.received payment.success].include?(status)
        return true if status.include?("paid") || status.include?("approved")

        false
      end

      def payment_reference_from(payload)
        data = payload.is_a?(Hash) ? payload : {}
        metadata = data["metadata"].is_a?(Hash) ? data["metadata"] : {}
        (data["external_reference"] || data["externalReference"] || data["reference"] ||
          metadata["external_reference"] || metadata["externalReference"] || data["externalId"] ||
          data.dig("payment", "external_reference") || data["pix_payment_id"] || metadata["pix_payment_id"]).to_s.presence
      end

      # Provider payloads use keys such as txid, chargeId and paymentId; our
      # normalized stub payload uses transaction_id.
      def payment_transaction_id_from(payload)
        data = payload.is_a?(Hash) ? payload : {}
        metadata = data["metadata"].is_a?(Hash) ? data["metadata"] : {}
        (data["transaction_id"] || data["txid"] ||
          data.dig("payment", "transaction_id") || data.dig("payment", "txid") ||
          data["endToEndId"] || data["chargeId"] ||
          data.dig("pix", "transaction_id") || data.dig("pix", "txid") ||
          metadata["transaction_id"] || metadata["txid"] || data["paymentId"]).to_s.presence
      end

      def payment_order_id_from(payload)
        data = payload.is_a?(Hash) ? payload : {}
        metadata = data["metadata"].is_a?(Hash) ? data["metadata"] : {}
        (metadata["order_id"] || metadata["orderId"] || data["order_id"] || data["orderId"]).to_s.presence
      end
    end

    def initialize(tenant:, branch: nil, provider: nil)
      @tenant = tenant
      @branch = branch
      @provider = provider.to_s.strip.downcase.presence
      if @provider.present? && !Payments::Providers::Registry.provider?(@provider)
        raise ConfigurationError, "Unsupported payment provider: #{@provider}"
      end
    end

    def stub?
      @provider == "stub"
    end

    def create_payment(order: nil, expires_at: nil, amount_cents: nil, customer: nil)
      raise ConfigurationError, "payment order is required" if order.nil?

      Payments::ChargeProcessor.call(
        payment_method: "pix",
        order: order,
        tenant: @tenant,
        branch: @branch,
        customer: customer,
        expires_at: expires_at,
        amount_cents: amount_cents,
        provider_override: @provider
      )
    end
  end
end
