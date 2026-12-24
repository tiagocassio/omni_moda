require "json"
require "net/http"
require "openssl"
require "securerandom"
require "uri"

module Social
  # Client for the Instagram Graph API Content Publishing endpoints.
  #
  # Access tokens are sent in the Authorization header (never in the URL) and
  # redacted from error messages and inspect output so they do not leak to logs.
  #
  # In development/test, a safe stub mode is used automatically when the tenant
  # has no Instagram credentials (or when INSTAGRAM_STUB=true), so the whole
  # publish flow can be exercised without a live Meta app.
  class InstagramClient
    DEFAULT_BASE_URL = "https://graph.facebook.com/v23.0".freeze
    RATE_LIMIT_CODES = [ 4, 17, 32, 613 ].freeze
    AUTHENTICATION_CODES = [ 190 ].freeze
    NETWORK_ERRORS = [
      Net::OpenTimeout, Net::ReadTimeout, Timeout::Error, SocketError,
      Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::EHOSTUNREACH, OpenSSL::SSL::SSLError
    ].freeze

    class Error < StandardError; end
    class ConfigurationError < Error; end
    class MissingCredentialsError < ConfigurationError; end
    class NetworkError < Error; end

    class ApiError < Error
      attr_reader :status, :code, :subcode

      def initialize(message, status: nil, code: nil, subcode: nil)
        @status = status
        @code = code
        @subcode = subcode
        super(message)
      end
    end

    class RateLimitError < ApiError; end
    class AuthenticationError < ApiError; end

    attr_reader :instagram_user_id, :base_url

    def initialize(instagram_user_id: nil, access_token: nil, base_url: nil, stub: nil)
      @instagram_user_id = instagram_user_id
      @access_token = access_token
      @base_url = (base_url.presence || ENV.fetch("INSTAGRAM_GRAPH_BASE_URL", DEFAULT_BASE_URL)).to_s.chomp("/")
      @stub = stub
    end

    def self.for_tenant(tenant, **options)
      new(instagram_user_id: tenant.instagram_user_id, access_token: tenant.instagram_access_token, **options)
    end

    def stub?
      return @stub unless @stub.nil?

      case ENV["INSTAGRAM_STUB"].to_s
      when "true" then true
      when "false" then false
      else !Rails.env.production? && credentials_missing?
      end
    end

    def credentials_missing?
      @instagram_user_id.blank? || @access_token.blank?
    end

    def inspect
      "#<#{self.class.name} base_url=#{@base_url.inspect} stub=#{stub?}>"
    end

    def create_container(media_type:, instagram_user_id: @instagram_user_id, access_token: @access_token,
                         image_url: nil, video_url: nil, children: nil, caption: nil,
                         share_to_feed: true, is_carousel_item: false)
      kind = media_type.to_s
      return stub_container_id if stub?

      ensure_credentials!(instagram_user_id, access_token)
      params = container_params(
        kind, image_url: image_url, video_url: video_url, children: children,
        caption: caption, share_to_feed: share_to_feed, is_carousel_item: is_carousel_item
      )
      data = request(:post, "#{instagram_user_id}/media", access_token: access_token, body: params)
      fetch_required(data, "id", "container id")
    end

    def container_status(container_id:, access_token: @access_token)
      return "FINISHED" if stub?

      ensure_access_token!(access_token)
      raise ArgumentError, "container_id is required" if container_id.blank?

      data = request(:get, container_id.to_s, access_token: access_token, query: { fields: "status_code" })
      fetch_required(data, "status_code", "status_code")
    end

    def publish_container(creation_id:, instagram_user_id: @instagram_user_id, access_token: @access_token)
      return stub_media_id if stub?

      ensure_credentials!(instagram_user_id, access_token)
      raise ArgumentError, "creation_id is required" if creation_id.blank?

      data = request(:post, "#{instagram_user_id}/media_publish", access_token: access_token,
                     body: { creation_id: creation_id })
      fetch_required(data, "id", "media id")
    end

    def media_permalink(instagram_media_id:, access_token: @access_token)
      return "https://www.instagram.com/p/#{instagram_media_id}/" if stub?

      ensure_access_token!(access_token)
      raise ArgumentError, "instagram_media_id is required" if instagram_media_id.blank?

      data = request(:get, instagram_media_id.to_s, access_token: access_token, query: { fields: "permalink" })
      data["permalink"].presence
    end

    private

    def container_params(kind, image_url:, video_url:, children:, caption:, share_to_feed:, is_carousel_item:)
      case kind
      when "image"
        raise ArgumentError, "image_url is required for image containers" if image_url.blank?

        params = { image_url: image_url }
        params[:is_carousel_item] = "true" if is_carousel_item
        params[:caption] = caption if caption.present? && !is_carousel_item
        params
      when "carousel"
        child_ids = Array(children).compact_blank.map(&:to_s)
        raise ArgumentError, "children is required for carousel containers" if child_ids.empty?

        params = { media_type: "CAROUSEL", children: child_ids.join(",") }
        params[:caption] = caption if caption.present?
        params
      when "reels"
        raise ArgumentError, "video_url is required for reels containers" if video_url.blank?

        params = {
          media_type: "REELS",
          video_url: video_url,
          share_to_feed: share_to_feed ? "true" : "false"
        }
        params[:caption] = caption if caption.present?
        params
      when "stories"
        if image_url.blank? && video_url.blank?
          raise ArgumentError, "image_url or video_url is required for stories containers"
        end

        params = { media_type: "STORIES" }
        if video_url.present?
          params[:video_url] = video_url
        else
          params[:image_url] = image_url
        end
        params
      else
        raise ArgumentError, "unsupported media_type: #{kind.inspect}"
      end
    end

    def ensure_access_token!(access_token)
      raise MissingCredentialsError, "Instagram access token is not configured" if access_token.blank?
    end

    def ensure_credentials!(instagram_user_id, access_token)
      ensure_access_token!(access_token)
      raise MissingCredentialsError, "Instagram user id is not configured" if instagram_user_id.blank?
    end

    def request(method, path, access_token:, body: nil, query: nil)
      uri = URI.parse("#{@base_url}/#{path.to_s.delete_prefix('/')}")
      uri.query = URI.encode_www_form(query) if query.present?

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = 5
      http.read_timeout = 15

      response = http.request(build_request(method, uri, body, access_token))
      handle_response(response, access_token)
    rescue *NETWORK_ERRORS => e
      raise NetworkError, redact("Instagram request failed: #{e.class}: #{e.message}", access_token)
    end

    def request_class(method)
      method == :post ? Net::HTTP::Post : Net::HTTP::Get
    end

    def build_request(method, uri, body, access_token)
      request = request_class(method).new(uri.request_uri)

      request["Accept"] = "application/json"
      request["Authorization"] = "Bearer #{access_token}"
      if body.present?
        request["Content-Type"] = "application/x-www-form-urlencoded"
        request.body = URI.encode_www_form(body)
      end
      request
    end

    def handle_response(response, access_token)
      status = response.code.to_i
      raw = response.body.to_s
      data = parse_json(raw)

      return data.is_a?(Hash) ? data : {} if status.between?(200, 299)

      error = data.is_a?(Hash) && data["error"].is_a?(Hash) ? data["error"] : {}
      code = error["code"]
      message = error["message"].to_s.presence || raw.presence || "HTTP #{status}"
      safe_message = redact("Instagram API error (#{status}): #{message.to_s.truncate(300)}", access_token)
      klass = error_class_for(status: status, code: code)

      raise klass.new(safe_message, status: status, code: code, subcode: error["error_subcode"])
    end

    def error_class_for(status:, code:)
      return RateLimitError if status == 429 || RATE_LIMIT_CODES.include?(code.to_i)
      return AuthenticationError if status == 401 || AUTHENTICATION_CODES.include?(code.to_i)

      ApiError
    end

    def parse_json(raw)
      JSON.parse(raw)
    rescue JSON::ParserError
      nil
    end

    def fetch_required(data, key, label)
      value = data.is_a?(Hash) ? data[key] : nil
      raise ApiError.new("Instagram API did not return a #{label}", status: 200) if value.blank?

      value.to_s
    end

    def redact(text, secret = @access_token)
      sanitized = text.to_s.dup
      if secret.present?
        [ secret.to_s, URI.encode_www_form_component(secret.to_s) ].uniq.each do |needle|
          sanitized.gsub!(needle, "[REDACTED]")
        end
      end
      sanitized.gsub!(/(access_token=)[^&\s"']+/i, "\\1[REDACTED]")
      sanitized
    end

    def stub_container_id
      "stub_container_#{SecureRandom.hex(8)}"
    end

    def stub_media_id
      "stub_media_#{SecureRandom.hex(8)}"
    end
  end
end
