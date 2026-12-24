require "uri"

module Social
  # Public URLs used in Instagram captions and media containers.
  module Urls
    class ConfigurationError < StandardError; end

    module_function

    def storefront(tenant)
      "#{base_url}/s/#{tenant.slug}"
    end

    def media_url(attachment)
      blob_url(attachment.blob)
    end

    def blob_url(blob)
      uri = URI.parse(media_base_url)
      options = { host: uri.host, protocol: uri.scheme }
      options[:port] = uri.port unless uri.port == uri.default_port

      Rails.application.routes.url_helpers.rails_blob_url(blob, **options)
    end

    def base_url
      configured = ENV["STOREFRONT_BASE_URL"].presence || ENV["APP_BASE_URL"].presence
      return configured.to_s.chomp("/") if configured

      if Rails.env.production?
        raise ConfigurationError, "APP_BASE_URL or STOREFRONT_BASE_URL must be configured in production"
      end

      "http://localhost:3001"
    end

    # Instagram fetches media from this URL. It defaults to the storefront base
    # URL, but can point to a public tunnel or CDN in production.
    def media_base_url
      (ENV["MEDIA_BASE_URL"].presence || base_url).to_s.chomp("/")
    end
  end
end
