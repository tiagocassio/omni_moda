# Public link-in-bio storefront (/s/:store_slug). No login required.
# Resolves the store by slug and renders only active products, inside the
# tenant context so RLS limits every query to that store.
class StorefrontsController < ApplicationController
  skip_before_action :require_authentication
  skip_after_action :verify_authorized

  def show
    tenant = Tenant.find_by(slug: params[:store_slug].to_s.strip.downcase)
    return render_not_found if tenant.nil?

    TenantContext.with_tenant(tenant) do
      @tenant = tenant
      @categories = tenant.products.active.where.not(category: [ nil, "" ]).distinct.order(:category).pluck(:category)
      @products = tenant.products.active.with_attached_photos.includes(:product_variants).order(created_at: :desc)
      @uncategorized = @products.any? { |product| product.category.blank? }
      render :show
    end
  end
end
