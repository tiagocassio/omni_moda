# frozen_string_literal: true

require "json"
require "net/http"
require "securerandom"
require "uri"

module Messaging
  class BaseAdapter
    STUB_ENV = {
      "instagram" => "INSTAGRAM_STUB",
      "whatsapp" => "WHATSAPP_STUB"
    }.freeze

    attr_reader :tenant, :branch

    def initialize(tenant:, branch: nil, driver: nil)
      @tenant = tenant
      @branch = branch
      @driver_override = driver
    end

    def channel
      raise NotImplementedError
    end

    def parse_webhook(_payload)
      raise NotImplementedError
    end

    def send_text(conversation:, text:, external_message_id: nil, comment_id: nil)
      raise NotImplementedError
    end

    def send_media(conversation:, media_url:, text: nil, external_message_id: nil, comment_id: nil)
      raise NotImplementedError
    end

    # Compatibility wrapper for callers that still use the generic entry point.
    def send_message(conversation:, body:, external_message_id: nil)
      send_text(conversation: conversation, text: body, external_message_id: external_message_id)
    end

    private

    def credential(name)
      branch_value = branch.public_send(name) if branch&.respond_to?(name)
      return branch_value if branch_value.present?
      return unless tenant.respond_to?(name)

      tenant.public_send(name)
    end

    def stub_delivery?(channel_name = nil)
      key = channel_name.to_s.presence || channel.to_s
      env_name = STUB_ENV.fetch(key, "MESSAGING_STUB")
      value = ENV[env_name].presence || ENV["MESSAGING_STUB"]
      return true if value.to_s == "true"
      return false if value.to_s == "false"

      !Rails.env.production?
    end

    def delivery_success(external_message_id)
      DeliveryResult.new(
        success: true,
        external_message_id: external_message_id.to_s.presence || "msg-#{SecureRandom.uuid}",
        error: nil
      )
    end

    def delivery_failure(error)
      DeliveryResult.new(success: false, external_message_id: nil, error: redact(error.to_s))
    end

    def post_json(url, body:, headers: {})
      uri = URI.parse(url)
      request = Net::HTTP::Post.new(uri)
      request["Content-Type"] = "application/json"
      headers.each { |key, value| request[key] = value }
      request.body = JSON.generate(body)

      response = Net::HTTP.start(
        uri.hostname, uri.port,
        use_ssl: uri.scheme == "https", open_timeout: 5, read_timeout: 10
      ) { |http| http.request(request) }

      raise Errors::DeliveryError, "Messaging provider returned #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      JSON.parse(response.body.to_s)
    rescue JSON::ParserError => e
      raise Errors::DeliveryError, "Messaging provider returned invalid JSON: #{e.message}"
    rescue Errors::DeliveryError
      raise
    rescue StandardError => e
      raise Errors::DeliveryError, "Messaging provider request failed: #{e.class}"
    end

    def stringify_payload(payload)
      raw = payload.respond_to?(:to_unsafe_h) ? payload.to_unsafe_h : payload.to_h
      JSON.parse(raw.to_json)
    end

    def parse_timestamp(value)
      return Time.current if value.blank?
      return value if value.is_a?(Time) || value.is_a?(ActiveSupport::TimeWithZone)

      if value.is_a?(String) && !value.match?(/\A\d+(\.\d+)?\z/)
        return Time.zone.parse(value) || Time.current
      end

      numeric = value.to_f
      numeric > 10_000_000_000 ? Time.zone.at(numeric / 1000.0) : Time.zone.at(numeric)
    rescue ArgumentError, TypeError
      Time.current
    end

    def redact(message)
      tokens = [
        credential(:wuzapi_token),
        credential(:whatsapp_access_token),
        credential(:instagram_access_token),
        credential(:webhook_verify_token)
      ].compact.map(&:to_s).reject(&:blank?)

      tokens.reduce(message.to_s) { |result, token| result.gsub(token, "[FILTERED]") }
    end
  end
end
