# Public link-in-bio storefront (/s/:store_slug). No login required.
# Resolves the store by slug and renders only active products, inside the
# tenant context so RLS limits every query to that store.
class StorefrontsController < ApplicationController
  skip_before_action :require_authentication
  skip_after_action :verify_authorized

  def show
    tenant = tenant_for_storefront
    return render_not_found if tenant.nil?

    OmniModa::TenantContext.with(tenant) do
      @tenant = tenant
      result = QueryBus.ask(StorefrontCatalog, scope: tenant.products.active, tenant: tenant)
      @products = result.products
      @categories = result.categories
      @uncategorized = result.uncategorized
      @try_on_variants = ProductVariant.joins(:product)
        .where(products: { tenant_id: tenant.id, active: true })
        .includes(:product)
        .order(:sku)
      @try_on_ref = session[:storefront_try_on_ref].presence
      @try_on_consent =
        if @try_on_ref.present?
          TryOnConsent.active
            .where(tenant_id: tenant.id, channel: "storefront", external_user_id: @try_on_ref)
            .recent
            .first
        end
      render :show
    end
  end

  def reserve
    tenant = tenant_for_storefront
    return render_not_found if tenant.nil?

    OmniModa::TenantContext.with(tenant, scope: "tenant") do
      variant = find_variant(tenant)
      if variant.nil?
        redirect_to storefront_path(tenant.slug), alert: t("storefront.checkout.variant_unavailable")
        return
      end

      result = CommandBus.dispatch(
        Inventory::Commands::CreateReservation,
        product_variant: variant,
        tenant: tenant,
        branch: variant.branch,
        external_customer_reference: customer_contact_reference,
        quantity: checkout_quantity,
        metadata: { "source" => "storefront", "storefront_slug" => tenant.slug }
      )

      if result.success
        redirect_to storefront_path(tenant.slug),
                    notice: t("storefront.checkout.reserved", sku: variant.sku, quantity: checkout_quantity)
      else
        redirect_to storefront_path(tenant.slug), alert: result.error.presence || t("storefront.checkout.failed")
      end
    end
  end

  def checkout
    tenant = tenant_for_storefront
    return render_not_found if tenant.nil?

    OmniModa::TenantContext.with(tenant, scope: "tenant") do
      variant = find_variant(tenant)
      if variant.nil?
        redirect_to storefront_path(tenant.slug), alert: t("storefront.checkout.variant_unavailable")
        return
      end

      result = CommandBus.dispatch(
        Checkout::Commands::CreateOrderWithPix,
        product_variant: variant,
        tenant: tenant,
        branch: variant.branch,
        quantity: checkout_quantity,
        customer_name: customer_name_value,
        customer_contact: customer_contact_value,
        channel: "storefront",
        metadata: { "source" => "storefront", "storefront_slug" => tenant.slug },
        idempotency_key: request_value(:checkout_token)
      )

      if result.success
        @tenant = tenant
        @product = variant.product
        @variant = variant
        @reservation = result.reservation
        @order = result.order
        @pix_payment = result.pix_payment
        @expires_at = @pix_payment.expires_at
        render :checkout
      else
        redirect_to storefront_path(tenant.slug), alert: result.error.presence || t("storefront.checkout.failed")
      end
    end
  end

  def order
    tenant = tenant_for_storefront
    return render_not_found if tenant.nil?

    OmniModa::TenantContext.with(tenant, scope: "tenant") do
      @tenant = tenant
      @order = find_storefront_order(tenant)
      return render_not_found if @order.nil?

      @pix_payment = @order.pix_payment
      @reservation = @order.stock_reservation
      item = @order.order_items.first
      @variant = item&.product_variant
      @product = @variant&.product
      @expires_at = @pix_payment&.expires_at
      render :checkout
    end
  end

  private

  def tenant_for_storefront
    Tenant.find_by(slug: params[:store_slug].to_s.strip.downcase)
  end

  def find_storefront_order(tenant)
    identifier = params[:code].to_s.strip
    order = tenant.orders.includes(:order_items, :stock_reservation, :pix_payment).find_by(code: identifier.upcase)
    return order if order

    return tenant.orders.includes(:order_items, :stock_reservation, :pix_payment).find_by(id: identifier) if valid_uuid?(identifier)

    nil
  end

  def find_variant(tenant)
    scope = ProductVariant.where(tenant_id: tenant.id)
    variant_id = request_value(:product_variant_id).presence || request_value(:variant_id).presence
    variant =
      if variant_id.present? && valid_uuid?(variant_id)
        scope.find_by(id: variant_id)
      elsif request_value(:sku).present?
        scope.where("UPPER(sku) = ?", request_value(:sku).to_s.strip.upcase).first
      end
    return nil if variant.nil? || variant.product.nil? || !variant.product.active?

    variant
  end

  def checkout_quantity
    value = request_value(:quantity).presence || 1
    Integer(value, exception: false).to_i.clamp(1, 20)
  end

  def customer_name_value
    request_value(:customer_name).to_s.strip.presence || t("storefront.checkout.guest_name")
  end

  def customer_contact_value
    request_value(:customer_contact).to_s.strip.presence ||
      request_value(:customer_whatsapp).to_s.strip.presence ||
      request_value(:customer_email).to_s.strip.presence ||
      "storefront"
  end

  def customer_contact_reference
    customer_contact_value
  end

  def request_value(key)
    nested = params[:checkout].presence || params[:reservation].presence
    value =
      if nested.respond_to?(:[])
        nested[key]
      end
    value.presence || params[key]
  end

  def valid_uuid?(value)
    value.to_s.match?(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i)
  end
end
