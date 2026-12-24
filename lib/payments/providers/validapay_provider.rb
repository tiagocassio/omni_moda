# frozen_string_literal: true

require "digest"
require "json"
require "net/http"
require "openssl"
require "securerandom"
require "time"
require "uri"

module Payments
  module Providers
    # ValidaPay Pix adapter. Uses OAuth2 client credentials, caches access tokens per
    # integration/client and keeps provider secrets out of errors and inspect output.
    class ValidapayProvider
      PRODUCTION_API_URL = "https://api.validapay.com.br"
      SANDBOX_API_URL = "https://sandbox.validapay.com.br"
      PRODUCTION_AUTH_URL = "https://oauth2.validapay.com.br"
      SANDBOX_AUTH_URL = "https://oauth2-sandbox.validapay.com.br"
      OAUTH_SCOPE = "charges/write"
      TOKEN_EXPIRY_BUFFER_SECONDS = 60
      DEFAULT_TOKEN_TTL_SECONDS = 3600
      WEBHOOK_TOLERANCE_SECONDS = 300
      OPEN_TIMEOUT = 5
      READ_TIMEOUT = 15
      NETWORK_ERRORS = [
        Net::OpenTimeout, Net::ReadTimeout, Timeout::Error, SocketError,
        Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::EHOSTUNREACH, OpenSSL::SSL::SSLError
      ].freeze

      attr_reader :tenant, :branch, :base_url, :auth_url, :integration

      class << self
        def default_base_url
          Rails.env.production? ? PRODUCTION_API_URL : SANDBOX_API_URL
        end

        def resolve_base_url(explicit = nil)
          (explicit.presence || ENV["VALIDAPAY_BASE_URL"].presence || default_base_url).to_s.chomp("/")
        end

        def resolve_auth_url(explicit = nil, base_url: nil)
          return (explicit.presence || ENV["VALIDAPAY_AUTH_URL"].presence).to_s.chomp("/") if explicit.present? || ENV["VALIDAPAY_AUTH_URL"].present?

          base = (base_url || resolve_base_url).to_s.chomp("/")
          case base
          when PRODUCTION_API_URL
            PRODUCTION_AUTH_URL
          when SANDBOX_API_URL
            SANDBOX_AUTH_URL
          else
            base.include?("sandbox") ? SANDBOX_AUTH_URL : (base.include?("api.") ? PRODUCTION_AUTH_URL : base)
          end
        end

        def webhook_secret_for(integration)
          secret = integration.respond_to?(:credential) ? integration.credential("webhook_secret") : nil
          secret.presence || ENV["VALIDAPAY_WEBHOOK_SECRET"].presence
        end

        def webhook_authorized?(integration:, raw_body:, headers:, params: {})
          valid_webhook_signature?(
            raw_body: raw_body,
            headers: headers,
            secret: webhook_secret_for(integration)
          )
        end

        def valid_webhook_signature?(raw_body:, headers:, secret:)
          verify_webhook!(raw_body: raw_body, headers: headers, secret: secret)
          true
        rescue Payments::PixProvider::Error
          false
        end

        def verify_webhook!(raw_body:, headers:, secret:)
          raise Payments::PixProvider::ConfigurationError, "ValidaPay webhook secret is not configured" if secret.blank?

          signature_header = header_value(headers, "X-Webhook-Signature")
          raise Payments::PixProvider::WebhookSignatureError, "Invalid ValidaPay webhook signature" if signature_header.blank?

          valid = if valida_parts?(signature_header)
            verify_composite_signature(signature_header, raw_body, secret)
          else
            verify_simple_signature(signature_header, raw_body, secret)
          end
          raise Payments::PixProvider::WebhookSignatureError, "Invalid ValidaPay webhook signature" unless valid

          true
        end

        private

        def valida_parts?(header)
          header.include?("t=") || header.include?("v1=")
        end

        def verify_composite_signature(header, raw_body, secret)
          parts = header.split(",").each_with_object({}) do |part, result|
            key, value = part.split("=", 2)
            result[key.to_s.strip] = value.to_s.strip if key.present?
          end
          timestamp = parts["t"]
          received = parts["v1"]
          return false if timestamp.blank? || received.blank?
          return false unless fresh_timestamp?(timestamp)

          expected = OpenSSL::HMAC.hexdigest("SHA256", secret.to_s, "#{timestamp}.#{raw_body}")
          secure_compare(expected, received)
        end

        def verify_simple_signature(header, raw_body, secret)
          received = header.delete_prefix("sha256=")
          expected = OpenSSL::HMAC.hexdigest("SHA256", secret.to_s, raw_body.to_s)
          secure_compare(expected, received)
        end

        def fresh_timestamp?(timestamp)
          raw = timestamp.to_s.strip
          return false unless /\A\d+\z/.match?(raw)

          timestamp_ms = raw.length >= 13 ? raw.to_i : raw.to_i * 1000
          age_ms = (Time.current.to_f * 1000).to_i - timestamp_ms
          age_ms.abs <= WEBHOOK_TOLERANCE_SECONDS * 1000
        end

        def secure_compare(left, right)
          ActiveSupport::SecurityUtils.secure_compare(
            Digest::SHA256.hexdigest(left.to_s),
            Digest::SHA256.hexdigest(right.to_s)
          )
        end

        def header_value(headers, name)
          return nil if headers.nil?

          value = headers[name] if headers.respond_to?(:[])
          value = headers[name.downcase] if value.blank? && headers.respond_to?(:[])
          value = headers[name.to_sym] if value.blank? && headers.respond_to?(:[])
          value = value.first if value.is_a?(Array)
          value.to_s.presence
        end
      end

      def initialize(integration: nil, tenant: nil, branch: nil, client_id: nil, client_secret: nil,
                     webhook_secret: nil, base_url: nil, auth_url: nil, cache: nil)
        @integration = integration
        @tenant = tenant
        @branch = branch
        settings = integration.respond_to?(:settings_data) ? integration.settings_data : {}
        @client_id = client_id.presence || integration&.credential("client_id") || ENV["VALIDAPAY_CLIENT_ID"].presence
        @client_secret = client_secret.presence || integration&.credential("client_secret") ||
                         ENV["VALIDAPAY_CLIENT_SECRET"].presence
        @webhook_secret = webhook_secret.presence || integration&.credential("webhook_secret") ||
                          ENV["VALIDAPAY_WEBHOOK_SECRET"].presence
        @base_url = self.class.resolve_base_url(base_url.presence || settings["base_url"])
        @auth_url = self.class.resolve_auth_url(auth_url.presence || settings["auth_url"], base_url: @base_url)
        @open_timeout = positive_timeout(settings["open_timeout_seconds"], OPEN_TIMEOUT)
        @read_timeout = positive_timeout(settings["read_timeout_seconds"], READ_TIMEOUT)
        @cache = cache || Rails.cache
        @auth_retried = false
      end

      def inspect
        "#<#{self.class.name} integration_id=#{@integration&.id} base_url=#{@base_url.inspect} configured=#{configured?}>"
      end

      def configured?
        @client_id.present? && @client_secret.present?
      end

      def create_pix_charge(order:, customer: nil, expires_at: nil, amount_cents: nil)
        ensure_credentials!
        raise Payments::PixProvider::ConfigurationError, "ValidaPay order is required" if order.nil?

        amount = amount_cents.presence || order.total_cents.to_i
        expires = expires_at || order.stock_reservation&.expires_at
        external_reference = "PIX-#{SecureRandom.hex(8).upcase}"
        metadata = build_metadata(order: order, external_reference: external_reference)
        customer_payload, expiration = build_customer(customer || order_customer(order), expires_at: expires)

        body = {
          amount: (amount.to_i / 100.0).round(2),
          paymentMethod: "pix",
          metadata: metadata
        }
        body[:externalTxid] = order.code.to_s if order.code.present?
        body[:customer] = customer_payload if customer_payload.present?
        body[:expiration] = expiration if expiration.present?

        data = request_json(:post, "#{@base_url}/v1/charges/pix", token: access_token, body: body)
        normalized_response(data, amount: amount, external_reference: external_reference, expires_at: expires, metadata: metadata)
      end

      def verify_webhook!(raw_body:, headers:, secret: nil)
        self.class.verify_webhook!(
          raw_body: raw_body,
          headers: headers,
          secret: secret.presence || @webhook_secret
        )
      end

      private

      def positive_timeout(value, default)
        parsed = value.to_i
        parsed.positive? ? parsed : default
      end

      def ensure_credentials!
        return if configured?

        raise Payments::PixProvider::ConfigurationError, "ValidaPay client credentials are not configured"
      end

      def access_token
        ensure_credentials!
        cached = @cache.read(token_cache_key)
        return cached if cached.present?

        fetch_access_token
      end

      def fetch_access_token
        response = perform_request(
          :post,
          "#{@auth_url}/auth/token",
          form: {
            grant_type: "client_credentials",
            client_id: @client_id,
            client_secret: @client_secret,
            scope: OAUTH_SCOPE
          }
        )
        data = handle_response(response, nil)
        token = data["access_token"].to_s.presence
        if token.blank?
          raise Payments::PixProvider::ApiError.new("ValidaPay OAuth response did not include an access token", status: 200)
        end

        ttl = token_ttl(data["expires_in"])
        @cache.write(token_cache_key, token, expires_in: ttl)
        token
      end

      def token_ttl(expires_in)
        parsed = expires_in.to_i
        parsed = DEFAULT_TOKEN_TTL_SECONDS if parsed <= 0
        [ parsed - TOKEN_EXPIRY_BUFFER_SECONDS, 1 ].max
      end

      def token_cache_key
        digest = Digest::SHA256.hexdigest([ @integration&.id, @client_id, @base_url, @auth_url ].join(":"))
        "validapay:oauth_token:#{digest}"
      end

      def invalidate_token!
        @cache.delete(token_cache_key)
      end

      def request_json(method, url, token:, body:)
        response = perform_request(method, url, token: token, body: body)
        if response.code.to_i == 401 && !@auth_retried
          @auth_retried = true
          invalidate_token!
          token = access_token
          response = perform_request(method, url, token: token, body: body)
        end
        handle_response(response, token)
      end

      def perform_request(method, url, token: nil, body: nil, form: nil)
        uri = URI.parse(url)
        request = request_class(method).new(uri.request_uri)
        request["Accept"] = "application/json"
        if form.present?
          request["Content-Type"] = "application/x-www-form-urlencoded"
          request.body = URI.encode_www_form(form)
        elsif body.present?
          request["Content-Type"] = "application/json"
          request.body = JSON.generate(body)
        end
        request["Authorization"] = "Bearer #{token}" if token.present?

        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = uri.scheme == "https"
        http.open_timeout = @open_timeout
        http.read_timeout = @read_timeout
        http.request(request)
      rescue Net::ReadTimeout, Timeout::Error, Errno::ECONNRESET => e
        raise Payments::PixProvider::ApiError.new(
          redact("ValidaPay request failed: #{e.class}: #{e.message}", token),
          code: "timeout", ambiguous: true
        )
      rescue *NETWORK_ERRORS => e
        raise Payments::PixProvider::ApiError.new(
          redact("ValidaPay request failed: #{e.class}: #{e.message}", token),
          code: "network_error"
        )
      end

      def request_class(method)
        method == :get ? Net::HTTP::Get : Net::HTTP::Post
      end

      def handle_response(response, token)
        status = response.code.to_i
        data = parse_json(response.body)
        return data if status.between?(200, 299) && data.is_a?(Hash)

        error = data.is_a?(Hash) && data["error"].is_a?(Hash) ? data["error"] : (data.is_a?(Hash) ? data : {})
        code = error["code"].presence
        message = error["message"].to_s.presence || response.body.to_s.presence || "HTTP #{status}"
        safe_message = redact("ValidaPay API error (#{status}): #{message.to_s.truncate(300)}", token)
        raise Payments::PixProvider::ApiError.new(safe_message, status: status, code: code)
      end

      def parse_json(raw)
        JSON.parse(raw.to_s)
      rescue JSON::ParserError
        nil
      end

      def normalized_response(data, amount:, external_reference:, expires_at:, metadata:)
        response_metadata = data["metadata"].is_a?(Hash) ? data["metadata"] : {}
        reference = response_metadata["external_reference"].presence || data["external_reference"].presence ||
                    data["externalReference"].presence || external_reference
        transaction_id = (data["transaction_id"] || data["txid"] || data["chargeId"] ||
                          data.dig("pix", "transaction_id") || data.dig("pix", "txid") ||
                          data.dig("charge", "id")).to_s.presence
        payload = data["copy_and_paste"] || data["qr_code_payload"] || data["emv"] || data.dig("pix", "emv")
        qr_code_url = data["qr_code_url"] || data["qrCode"] || data.dig("pix", "qrCode") || data["qr_code"]
        if transaction_id.blank?
          raise Payments::PixProvider::ApiError.new("ValidaPay API did not return a charge id", status: 200)
        end
        if payload.blank?
          raise Payments::PixProvider::ApiError.new("ValidaPay API did not return a Pix code", status: 200)
        end

        expiry = parse_expiration(
          data["expiration"] || data["expires_at"] || data["expiresAt"] || data.dig("pix", "expiresAt") || data["dueDate"]
        ) || expires_at
        raw_payload = data.merge(
          "amount_cents" => amount.to_i,
          "external_reference" => reference.to_s,
          "transaction_id" => transaction_id,
          "metadata" => response_metadata.presence || metadata
        ).compact

        Payments::PixProvider::Result.new(
          success: true,
          provider: "validapay",
          external_reference: reference.to_s,
          transaction_id: transaction_id,
          qr_code_payload: payload.to_s,
          qr_code_url: qr_code_url.to_s.presence,
          expires_at: expiry,
          raw_payload: raw_payload,
          error: nil
        )
      end

      def build_metadata(order:, external_reference:)
        branch = @branch || order.branch
        {
          "tenant_id" => @tenant&.id.to_s,
          "branch_id" => branch&.id.to_s,
          "order_id" => order.id.to_s,
          "order_code" => order.code.to_s,
          "external_reference" => external_reference
        }.compact_blank
      end

      def build_customer(customer, expires_at:)
        data = customer.respond_to?(:to_h) ? customer.to_h.deep_stringify_keys : {}
        name = data["name"].presence || data["customer_name"].presence
        email = data["email"].presence
        phone = data["phone"].presence || data["phone_number"].presence
        document = data["documentNumber"].presence || data["document"].presence ||
                   data["document_number"].presence || data["tax_id"].presence || data["cpf_cnpj"].presence
        cep = data["cep"].presence || data["zip_code"].presence
        document_digits = document.to_s.gsub(/\D/, "").presence
        cep_digits = cep.to_s.gsub(/\D/, "").presence

        full_cobv = name.present? && document_digits.present? && cep_digits.present?
        expiration = full_cobv ? expiration_date(expires_at) : nil
        customer_payload = {}
        customer_payload["documentNumber"] = document_digits if document_digits.present?
        customer_payload["email"] = email if email.present?
        customer_payload["phone"] = normalize_phone(phone) if phone.present?
        if expiration.present?
          customer_payload["name"] = name
          customer_payload["cep"] = cep_digits
        end
        [ customer_payload, expiration ]
      end

      def expiration_date(expires_at)
        return nil if expires_at.blank?

        date = expires_at.respond_to?(:to_date) ? expires_at.to_date : Date.parse(expires_at.to_s)
        date >= Date.current ? date.iso8601 : nil
      rescue ArgumentError
        nil
      end

      def normalize_phone(phone)
        raw = phone.to_s.strip
        return raw if raw.start_with?("+")

        digits = raw.gsub(/\D/, "")
        return "+#{digits}" if digits.length.between?(10, 15)

        raw
      end

      def order_customer(order)
        contact = order.customer_contact.to_s.strip
        customer = { "name" => order.customer_name }
        if contact.include?("@")
          customer["email"] = contact
        elsif contact.present?
          customer["phone"] = contact
        end
        customer
      end

      def parse_expiration(value)
        return value if value.respond_to?(:iso8601) && !value.is_a?(String)
        return nil if value.blank?

        text = value.to_s
        if /\A\d{4}-\d{2}-\d{2}\z/.match?(text)
          Date.parse(text).end_of_day
        else
          Time.zone.parse(text)
        end
      rescue ArgumentError
        nil
      end

      def redact(text, token = nil)
        sanitized = text.to_s.dup
        [ @client_id, @client_secret, @webhook_secret, token ].compact_blank.uniq.each do |secret|
          needle = secret.to_s
          next if needle.length < 4

          [ needle, URI.encode_www_form_component(needle) ].uniq.each do |value|
            sanitized.gsub!(value, "[REDACTED]")
          end
        end
        sanitized.gsub!(/(client_secret=|access_token=)[^&\s"']+/i, "\\1[REDACTED]")
        sanitized.gsub!(/(Authorization:\s*Bearer\s+)[^\s"']+/i, "\\1[REDACTED]")
        sanitized
      end
    end
  end
end
