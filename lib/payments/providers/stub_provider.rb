# frozen_string_literal: true

require "openssl"
require "securerandom"

module Payments
  module Providers
    class StubProvider
      DEFAULT_EXPIRY_MINUTES = 15

      def self.webhook_authorized?(integration:, raw_body:, headers:, params: {})
        secret = integration&.credential("webhook_secret").to_s
        return Rails.env.local? if secret.blank?

        provided = webhook_token(headers, params)
        return true if provided.present? && secure_compare(secret, provided)

        signature = header_value(headers, "X-Pix-Signature") || header_value(headers, "X-Webhook-Signature") ||
                    header_value(headers, "X-Hub-Signature-256")
        return false if signature.blank?

        expected = "sha256=#{OpenSSL::HMAC.hexdigest("SHA256", secret, raw_body.to_s)}"
        secure_compare(expected, signature)
      end

      def self.webhook_token(headers, params)
        header_value(headers, "X-Webhook-Token") || header_value(headers, "X-Pix-Token") ||
          header_value(headers, "X-Api-Token") || bearer_token(headers) ||
          params[:token].presence || params["token"].presence
      end

      def self.bearer_token(headers)
        authorization = header_value(headers, "Authorization").to_s
        return nil unless authorization.start_with?("Bearer ")

        authorization.delete_prefix("Bearer ").presence
      end

      def self.header_value(headers, name)
        return nil if headers.nil?

        value = headers[name] if headers.respond_to?(:[])
        value = headers[name.downcase] if value.blank? && headers.respond_to?(:[])
        value = headers[name.to_sym] if value.blank? && headers.respond_to?(:[])
        value = value.first if value.is_a?(Array)
        value.to_s.presence
      end

      def self.secure_compare(left, right)
        ActiveSupport::SecurityUtils.secure_compare(
          Digest::SHA256.hexdigest(left.to_s),
          Digest::SHA256.hexdigest(right.to_s)
        )
      end

      private_class_method :webhook_token, :bearer_token, :header_value, :secure_compare

      def initialize(integration: nil, tenant: nil, branch: nil)
        @integration = integration
        @tenant = tenant
        @branch = branch
      end

      def create_pix_charge(order:, customer: nil, expires_at: nil, amount_cents: nil)
        amount = amount_cents.to_i
        amount = order.total_cents.to_i if amount.zero? && order
        expiry = expires_at || order&.stock_reservation&.expires_at || Time.current + DEFAULT_EXPIRY_MINUTES.minutes
        external_reference = "PIX-#{SecureRandom.hex(8).upcase}"
        transaction_id = SecureRandom.alphanumeric(32).upcase
        payload = {
          "provider" => "stub",
          "environment" => Rails.env.to_s,
          "order_id" => order&.id,
          "order_code" => order&.code,
          "customer" => customer.presence || order&.customer_name,
          "amount_cents" => amount,
          "external_reference" => external_reference,
          "transaction_id" => transaction_id,
          "expires_at" => expiry&.iso8601
        }.compact

        Payments::PixProvider::Result.new(
          success: true,
          provider: "stub",
          external_reference: external_reference,
          transaction_id: transaction_id,
          qr_code_payload: stub_qr_payload(
            external_reference: external_reference,
            amount_cents: amount,
            transaction_id: transaction_id
          ),
          qr_code_url: nil,
          expires_at: expiry,
          raw_payload: payload,
          error: nil
        )
      end

      private

      def stub_qr_payload(external_reference:, amount_cents:, transaction_id:)
        amount = format("%.2f", amount_cents.to_i / 100.0)
        "00020101021226580014BR.GOV.BCB.PIX0136#{external_reference}" \
          "520400005303986540#{amount.length}#{amount}5802BR5913OmniModa6009SAO PAULO" \
          "62170513#{transaction_id.truncate(25, omission: "")}6304#{luhn_checksum(transaction_id)}"
      end

      def luhn_checksum(value)
        digits = value.to_s.each_char.map(&:ord)
        checksum = digits.each_with_index.sum { |digit, index| index.even? ? digit * 3 : digit } % 10
        checksum.zero? ? "0" : (10 - checksum).to_s
      end
    end
  end
end
