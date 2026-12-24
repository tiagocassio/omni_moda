# Public link-in-bio storefront (/s/:store_slug). No login required.
# Resolves the store by slug and renders only active products, inside the
# tenant context so RLS limits every query to that store.
class StorefrontsController < ApplicationController
  skip_before_action :require_authentication
  skip_after_action :verify_authorized

  def show
    tenant = Tenant.find_by(slug: params[:store_slug].to_s.strip.downcase)
    return render_not_found if tenant.nil?

    OmniModa::TenantContext.with(tenant) do
      @tenant = tenant
      result = QueryBus.ask(StorefrontCatalog, scope: tenant.products.active, tenant: tenant)
      @products = result.products
      @categories = result.categories
      @uncategorized = result.uncategorized
      render :show
    end
  end
end
