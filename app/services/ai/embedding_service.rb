require "digest"
require "json"
require "net/http"

module Ai
  # Provider-agnostic text embedding adapter.
  #
  # Uses Gemini when GEMINI_API_KEY is configured. Without a key (development and
  # test), falls back to a deterministic local stub so the catalog keeps working
  # offline. Set EMBEDDING_PROVIDER=gemini or stub to force a provider.
  class EmbeddingService
    class Error < StandardError; end

    DEFAULT_MODEL = "text-embedding-004"
    DEFAULT_BASE_URL = "https://generativelanguage.googleapis.com"
    DEFAULT_DIMENSIONS = 768

    class << self
      def call(text, dimensions: self.dimensions)
        new(dimensions: dimensions).call(text)
      end

      def dimensions
        ENV.fetch("EMBEDDING_DIMENSIONS", DEFAULT_DIMENSIONS).to_i
      end

      def model
        ENV.fetch("GEMINI_EMBEDDING_MODEL", DEFAULT_MODEL)
      end

      def api_key
        ENV["GEMINI_API_KEY"].presence
      end

      def provider
        case ENV["EMBEDDING_PROVIDER"].to_s.downcase.presence
        when "stub" then :stub
        when "gemini" then :gemini
        else api_key ? :gemini : :stub
        end
      end
    end

    attr_reader :dimensions

    def initialize(dimensions: self.class.dimensions)
      @dimensions = dimensions.to_i
    end

    def call(text)
      raise ArgumentError, "text is required" unless text.to_s.strip.present?

      provider == :gemini ? gemini_embedding(text.to_s) : stub_embedding(text.to_s)
    end

    def provider
      self.class.provider
    end

    private

    def gemini_embedding(text)
      uri = URI.parse("#{base_url}/v1beta/models/#{self.class.model}:embedContent")
      request = Net::HTTP::Post.new(uri)
      request["Content-Type"] = "application/json"
      request["x-goog-api-key"] = self.class.api_key
      request.body = JSON.generate(
        model: "models/#{self.class.model}",
        content: { parts: [ { text: text } ] },
        outputDimensionality: dimensions
      )

      response = Net::HTTP.start(
        uri.hostname, uri.port,
        use_ssl: uri.scheme == "https", open_timeout: 10, read_timeout: 20
      ) { |http| http.request(request) }

      unless response.is_a?(Net::HTTPSuccess)
        raise Error, "Gemini embedding failed (#{response.code}): #{response.body.to_s[0, 200]}"
      end

      values = JSON.parse(response.body).dig("embedding", "values")
      raise Error, "Gemini embedding response did not include embedding values" unless values.is_a?(Array)

      values.map(&:to_f)
    rescue JSON::ParserError => e
      raise Error, "Gemini embedding response was not valid JSON: #{e.message}"
    end

    # Deterministic pseudo-embedding: same text always yields the same unit vector.
    def stub_embedding(text)
      bytes = Digest::SHA256.digest(text).bytes
      values = Array.new(dimensions) { |index| (bytes[index % bytes.length] - 127.5) / 127.5 }
      normalize(values)
    end

    def normalize(values)
      norm = Math.sqrt(values.sum { |value| value * value })
      return values if norm.zero?

      values.map { |value| value / norm }
    end

    def base_url
      ENV.fetch("GEMINI_API_BASE_URL", DEFAULT_BASE_URL).delete_suffix("/")
    end
  end
end
