# frozen_string_literal: true

# Opens the tenant context from the request subdomain for the whole request.
# Unknown store subdomains are handled by ApplicationController (404); bare
# domain requests and reserved platform subdomains run without a tenant.
class TenantScopeMiddleware
  def initialize(app)
    @app = app
  end

  def call(env)
    request = ActionDispatch::Request.new(env)
    tenant = Tenants::Resolver.call(request)

    if tenant
      OmniModa::TenantContext.with(tenant) do
        @app.call(env)
      end
    else
      @app.call(env)
    end
  end
end
