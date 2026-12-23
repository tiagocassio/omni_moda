module Tenants
  # Resolves the tenant from the request subdomain (for example,
  # "demo.localhost" or "demo.omnimoda.com.br" maps to the tenant with slug "demo").
  class Resolver
    # Subdomains that belong to the platform itself and never resolve to a store.
    RESERVED_SUBDOMAINS = %w[www app api].freeze

    def self.call(request)
      new(request).call
    end

    def self.reserved?(subdomain)
      RESERVED_SUBDOMAINS.include?(subdomain.to_s.downcase)
    end

    def initialize(request)
      @request = request
    end

    def call
      return nil if subdomain.blank? || self.class.reserved?(subdomain)

      Tenant.find_by(slug: subdomain)
    end

    private

    attr_reader :request

    def subdomain
      request.subdomain.to_s.downcase
    end
  end
end
