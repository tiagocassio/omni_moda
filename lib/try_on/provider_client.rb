# frozen_string_literal: true

require "base64"
require "json"
require "net/http"
require "uri"

module TryOn
  # Provider adapter for virtual try-on generation. Development and test use a
  # deterministic stub unless TRY_ON_STUB=false explicitly enables remote calls.
  class ProviderClient
    Result = Data.define(
      :success, :provider, :image_data, :content_type, :external_job_id, :raw_payload, :error
    ) do
      def success?
        success
      end

      def bytes
        image_data
      end

      def output
        image_data
      end

      def output_bytes
        image_data
      end
    end

    class Error < StandardError; end
    class ConfigurationError < Error; end
    class ProviderError < Error; end

    SUPPORTED_PROVIDERS = %w[stub gemini_image].freeze
    DEFAULT_GEMINI_BASE_URL = "https://generativelanguage.googleapis.com/v1beta"
    DEFAULT_GEMINI_MODEL = "gemini-2.5-flash-image"
    STUB_PNG = Base64.decode64(
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
    ).freeze

    attr_reader :tenant, :branch, :provider

    class << self
      def for(tenant:, branch: nil, provider: nil, api_key: nil)
        new(tenant: tenant, branch: branch, provider: provider, api_key: api_key)
      end

      def generate(**kwargs)
        job = kwargs[:try_on_job] || kwargs[:job]
        tenant = kwargs[:tenant] || job&.tenant
        branch = kwargs[:branch] || job&.branch
        provider = kwargs[:provider] || job&.provider
        self.for(tenant: tenant, branch: branch, provider: provider).generate(**kwargs)
      end

      def call(**kwargs)
        generate(**kwargs)
      end
    end

    def initialize(tenant:, branch: nil, provider: nil, api_key: nil)
      @tenant = tenant
      @branch = branch
      @provider = resolve_provider(provider)
      @api_key = api_key.presence || ENV["GEMINI_API_KEY"].presence || ENV["TRY_ON_API_KEY"].presence
    end

    def generate(try_on_job: nil, job: nil, source_photo: nil, product: nil, product_variant: nil,
                 variant: nil, prompt: nil, expires_at: nil)
      target = try_on_job || job
      product ||= target&.product
      product_variant ||= variant || target&.product_variant
      source = source_photo || target&.source_photo

      if stub?
        stub_payment_result(target: target, product: product, product_variant: product_variant, prompt: prompt)
      else
        remote_result(
          target: target, source: source, product: product, product_variant: product_variant,
          prompt: prompt, expires_at: expires_at
        )
      end
    rescue Error => e
      failure(e.message)
    rescue StandardError => e
      failure(redact(e.message))
    end

    alias call generate

    def stub?
      return true if provider == "stub"

      flag = ENV["TRY_ON_STUB"].to_s.strip.downcase
      return true if flag == "true"
      return false if flag == "false"
      return false if Rails.env.production?

      Rails.env.local?
    end

    def redact(text)
      value = text.to_s.dup
      secrets.compact.reject(&:blank?).each { |secret| value = value.gsub(secret, "[REDACTED]") }
      value.gsub(/(key=)[^&\s]+/, '\1[REDACTED]')
    end

    def inspect
      "#<#{self.class.name} provider=#{provider.inspect} tenant_id=#{tenant&.id.inspect} " \
        "branch_id=#{branch&.id.inspect} api_key=[REDACTED]>"
    end

    private

    def resolve_provider(explicit)
      requested = (explicit || ENV["TRY_ON_PROVIDER"]).to_s.strip.downcase
      requested = Rails.env.production? ? "gemini_image" : "stub" if requested.blank?
      unless SUPPORTED_PROVIDERS.include?(requested)
        raise ConfigurationError, "Unsupported try-on provider: #{requested}"
      end

      requested
    end

    def api_key
      @api_key
    end

    def secrets
      [ @api_key, ENV["GEMINI_API_KEY"], ENV["TRY_ON_API_KEY"] ]
    end

    def stub_payment_result(target:, product:, product_variant:, prompt:)
      job_id = target&.id || SecureRandom.uuid
      payload = {
        "provider" => "stub",
        "environment" => Rails.env.to_s,
        "try_on_job_id" => job_id,
        "product_id" => product&.id,
        "product_variant_id" => product_variant&.id,
        "prompt" => prompt.to_s.presence
      }.compact
      Result.new(
        success: true,
        provider: "stub",
        image_data: STUB_PNG.dup.force_encoding(Encoding::BINARY),
        content_type: "image/png",
        external_job_id: "stub-#{job_id}",
        raw_payload: payload,
        error: nil
      )
    end

    def remote_result(target:, source:, product:, product_variant:, prompt:, expires_at:)
      raise ConfigurationError, "TRY_ON provider credentials are not configured" if api_key.blank?

      source_bytes, source_content_type = source_image_bytes(source)
      raise ProviderError, "source photo is required for remote try-on" if source_bytes.blank?

      request_payload = {
        "contents" => [
          {
            "parts" => [
              { "inline_data" => { "mime_type" => source_content_type, "data" => Base64.strict_encode64(source_bytes) } },
              { "text" => remote_prompt(product, product_variant, prompt, expires_at) }
            ]
          }
        ]
      }
      response = post_remote(request_payload)
      parsed = parse_remote_response(response, target)
      Result.new(
        success: true,
        provider: provider,
        image_data: parsed[:bytes],
        content_type: parsed[:content_type],
        external_job_id: parsed[:external_job_id],
        raw_payload: parsed[:raw_payload],
        error: nil
      )
    end

    def remote_prompt(product, product_variant, prompt, expires_at)
      parts = [
        "Generate a photorealistic virtual try-on image of the person wearing the product.",
        "Product: #{product&.name}.",
        "Variant: #{[ product_variant&.color, product_variant&.size ].compact.join(' / ')}."
      ]
      parts << "Prompt: #{prompt}." if prompt.present?
      parts << "Expires at: #{expires_at&.iso8601}." if expires_at.present?
      parts.join(" ")
    end

    def post_remote(payload)
      uri = remote_uri
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      request = Net::HTTP::Post.new(uri.request_uri)
      request["Content-Type"] = "application/json"
      request["x-goog-api-key"] = api_key
      request.body = JSON.generate(payload)
      response = http.request(request)
      raise ProviderError, redact("try-on provider HTTP #{response.code}") unless response.is_a?(Net::HTTPSuccess)

      response
    end

    def remote_uri
      default_base = ENV.fetch("GEMINI_IMAGE_API_BASE_URL", DEFAULT_GEMINI_BASE_URL)
      model = ENV.fetch("GEMINI_IMAGE_MODEL", DEFAULT_GEMINI_MODEL)
      URI.parse("#{default_base}/models/#{model}:generateContent")
    end

    def parse_remote_response(response, target)
      body = JSON.parse(response.body.to_s)
      parts = Array(body.dig("candidates", 0, "content", "parts"))
      part = parts.find { |candidate| candidate.dig("inlineData", "data").present? || candidate.dig("inline_data", "data").present? }
      raise ProviderError, "try-on provider returned no image" if part.nil?

      data = part.dig("inlineData", "data") || part.dig("inline_data", "data")
      mime = part.dig("inlineData", "mimeType") || part.dig("inline_data", "mime_type") || "image/png"
      {
        bytes: Base64.decode64(data).force_encoding(Encoding::BINARY),
        content_type: mime,
        external_job_id: body["responseId"].presence || "remote-#{target&.id || SecureRandom.uuid}",
        raw_payload: {
          "provider" => provider,
          "response_id" => body["responseId"],
          "model" => ENV.fetch("GEMINI_IMAGE_MODEL", DEFAULT_GEMINI_MODEL)
        }.compact
      }
    rescue JSON::ParserError => e
      raise ProviderError, redact("try-on provider returned invalid JSON: #{e.message}")
    end

    def source_image_bytes(source)
      return [ nil, nil ] if source.nil?
      return [ source, "image/png" ] if source.is_a?(String)

      if source.respond_to?(:blob) && source.blob.present?
        blob = source.blob
        return [ blob.download, blob.content_type.presence || "image/png" ]
      end

      if source.respond_to?(:download) && source.respond_to?(:content_type)
        return [ source.download, source.content_type.presence || "image/png" ]
      end

      if source.respond_to?(:read)
        source.rewind if source.respond_to?(:rewind)
        mime = source.respond_to?(:content_type) ? source.content_type.presence : nil
        return [ source.read, mime || "image/png" ]
      end

      [ nil, nil ]
    rescue ActiveStorage::FileNotFoundError => e
      raise ProviderError, redact("source photo unavailable: #{e.message}")
    end

    def failure(message)
      Result.new(
        success: false,
        provider: provider,
        image_data: nil,
        content_type: nil,
        external_job_id: nil,
        raw_payload: nil,
        error: redact(message)
      )
    end
  end
end
