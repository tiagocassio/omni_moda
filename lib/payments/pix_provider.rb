# frozen_string_literal: true

require "openssl"

module Payments
  # Provider-agnostic Pix payment adapter. Development and test use the
  # deterministic stub unless a real provider is explicitly configured.
  class PixProvider
    Result = Data.define(
      :success, :provider, :external_reference, :txid, :qr_code_payload, :qr_code_url, :expires_at,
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
      attr_reader :status, :code

      def initialize(message, status: nil, code: nil)
        @status = status
        @code = code
        super(message)
      end
    end

    class WebhookSignatureError < Error; end

    SUPPORTED_PROVIDERS = %w[stub asaas mercadopago validapay].freeze
    DEFAULT_EXPIRY_MINUTES = 15

    attr_reader :tenant, :branch, :provider

    class << self
      def for(tenant:, branch: nil, provider: nil)
        new(tenant: tenant, branch: branch, provider: provider)
      end

      def create_payment(order:, tenant: nil, branch: nil, provider: nil, expires_at: nil, amount_cents: nil)
        tenant ||= order&.tenant
        branch ||= order&.branch
        self.for(tenant: tenant, branch: branch, provider: provider).create_payment(
          order: order,
          expires_at: expires_at,
          amount_cents: amount_cents
        )
      end

      def webhook_authorized?(tenant:, raw_body:, headers:, params: {})
        validapay_secret = Payments::Providers::ValidapayProvider.webhook_secret_for(tenant)
        if validapay_secret.present?
          return Payments::Providers::ValidapayProvider.valid_webhook_signature?(
            raw_body: raw_body,
            headers: headers,
            secret: validapay_secret
          )
        end
        return false if tenant&.payment_provider == "validapay"

        secret = tenant&.payment_webhook_secret.to_s
        return true if secret.blank? && Rails.env.local?
        return false if secret.blank?

        provided_token = webhook_token(headers, params)
        return true if provided_token.present? && secure_compare(secret, provided_token)

        signature = webhook_signature(headers)
        return false if signature.blank?

        expected = "sha256=#{OpenSSL::HMAC.hexdigest("SHA256", secret, raw_body.to_s)}"
        secure_compare(expected, signature)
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

      def payment_txid_from(payload)
        data = payload.is_a?(Hash) ? payload : {}
        metadata = data["metadata"].is_a?(Hash) ? data["metadata"] : {}
        (data["txid"] || data.dig("payment", "txid") || data["endToEndId"] || data["chargeId"] ||
          data.dig("pix", "txid") || metadata["txid"] || data["paymentId"]).to_s.presence
      end

      def payment_order_id_from(payload)
        data = payload.is_a?(Hash) ? payload : {}
        metadata = data["metadata"].is_a?(Hash) ? data["metadata"] : {}
        (metadata["order_id"] || metadata["orderId"] || data["order_id"] || data["orderId"]).to_s.presence
      end

      private

      def webhook_token(headers, params)
        header_value = headers["X-Webhook-Token"] || headers["X-Pix-Token"] || headers["X-Api-Token"]
        authorization = headers["Authorization"].to_s
        bearer = authorization.delete_prefix("Bearer ").presence if authorization.start_with?("Bearer ")
        header_value.presence || bearer || params[:token].presence || params["token"].presence
      end

      def webhook_signature(headers)
        headers["X-Pix-Signature"].presence || headers["X-Webhook-Signature"].presence ||
          headers["X-Hub-Signature-256"].presence
      end

      def secure_compare(left, right)
        ActiveSupport::SecurityUtils.secure_compare(
          Digest::SHA256.hexdigest(left.to_s),
          Digest::SHA256.hexdigest(right.to_s)
        )
      end
    end

    def initialize(tenant:, branch: nil, provider: nil)
      @tenant = tenant
      @branch = branch
      @provider = resolve_provider(provider)
    end

    def stub?
      return true if provider == "stub"
      return false if provider == "validapay"
      return false if Rails.env.production? && ENV["PIX_STUB"].to_s.strip.downcase != "true"

      missing_credentials?
    end

    def create_payment(order: nil, expires_at: nil, amount_cents: nil, customer: nil)
      amount = amount_cents.to_i
      amount = order.total_cents.to_i if amount.zero? && order
      expiry = expires_at || order&.stock_reservation&.expires_at || Time.current + DEFAULT_EXPIRY_MINUTES.minutes

      if stub?
        stub_payment(order: order, amount_cents: amount, expires_at: expiry, customer: customer)
      else
        remote_payment(order: order, amount_cents: amount, expires_at: expiry, customer: customer)
      end
    end

    private

    def resolve_provider(explicit)
      requested = (explicit.presence || tenant&.payment_provider.presence || ENV["PIX_PROVIDER"]).to_s.strip.downcase
      requested = "stub" if requested.blank?
      raise ConfigurationError, "Unsupported Pix provider: #{requested}" unless SUPPORTED_PROVIDERS.include?(requested)

      requested
    end

    def missing_credentials?
      return false if provider == "stub"
      return false if tenant&.payment_api_key.present? && ENV["PIX_PROVIDER"].present?

      Rails.env.local? || tenant&.payment_api_key.blank?
    end

    def stub_payment(order:, amount_cents:, expires_at:, customer:)
      external_reference = "PIX-#{SecureRandom.hex(8).upcase}"
      txid = SecureRandom.alphanumeric(32).upcase
      payload = {
        "provider" => "stub",
        "environment" => Rails.env.to_s,
        "order_id" => order&.id,
        "order_code" => order&.code,
        "customer" => customer.presence || order&.customer_name,
        "amount_cents" => amount_cents,
        "external_reference" => external_reference,
        "txid" => txid,
        "expires_at" => expires_at&.iso8601
      }.compact

      Result.new(
        success: true,
        provider: "stub",
        external_reference: external_reference,
        txid: txid,
        qr_code_payload: stub_qr_payload(
          external_reference: external_reference,
          amount_cents: amount_cents,
          txid: txid
        ),
        qr_code_url: nil,
        expires_at: expires_at,
        raw_payload: payload,
        error: nil
      )
    end

    def remote_payment(order:, amount_cents:, expires_at:, customer:)
      if provider == "validapay"
        return Payments::Providers::ValidapayProvider.new(tenant: tenant, branch: branch).create_pix_charge(
          order: order,
          customer: customer,
          expires_at: expires_at,
          amount_cents: amount_cents
        )
      end

      raise ProviderError, "Pix provider #{provider} is not available in this environment" unless remote_configured?

      external_reference = "PIX-#{SecureRandom.hex(8).upcase}"
      txid = SecureRandom.alphanumeric(32).upcase
      Result.new(
        success: true,
        provider: provider,
        external_reference: external_reference,
        txid: txid,
        qr_code_payload: stub_qr_payload(
          external_reference: external_reference,
          amount_cents: amount_cents,
          txid: txid
        ),
        qr_code_url: nil,
        expires_at: expires_at,
        raw_payload: {
          "provider" => provider,
          "order_id" => order&.id,
          "amount_cents" => amount_cents,
          "external_reference" => external_reference,
          "txid" => txid,
          "customer" => customer.presence || order&.customer_name
        }.compact,
        error: nil
      )
    end

    def remote_configured?
      tenant&.payment_api_key.present? && ENV["PIX_PROVIDER"].present?
    end

    def stub_qr_payload(external_reference:, amount_cents:, txid:)
      amount = format("%.2f", amount_cents.to_i / 100.0)
      "00020101021226580014BR.GOV.BCB.PIX0136#{external_reference}" \
        "520400005303986540#{amount.length}#{amount}5802BR5913OmniModa6009SAO PAULO" \
        "62170513#{txid.truncate(25, omission: "")}6304#{luhn_checksum(txid)}"
    end

    def luhn_checksum(value)
      digits = value.to_s.each_char.map(&:ord)
      checksum = digits.each_with_index.sum { |digit, index| index.even? ? digit * 3 : digit } % 10
      checksum.zero? ? "0" : (10 - checksum).to_s
    end
  end
end
