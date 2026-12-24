# frozen_string_literal: true

module Ai
  module Tools
    class GetStorefrontLinks < BaseTool
      def call
        current_tenant = require_tenant!
        product_id = options[:product_id].to_s.strip.presence
        raise InvalidArgumentsError, "product_id is required" if product_id.blank?
        return payload(found: false, product_id: product_id) unless valid_uuid?(product_id)

        product = Product.where(tenant_id: current_tenant.id).active.find_by(id: product_id)
        return payload(found: false, product_id: product_id) if product.nil?

        effective_branch_id = branch_id_option
        variants = ProductVariant.where(tenant_id: current_tenant.id, product_id: product.id)
        variants = variants.where(branch_id: effective_branch_id) if effective_branch_id.present?
        variant = variants.order(:sku, :id).to_a.find(&:in_stock?) || variants.order(:sku, :id).first

        storefront_path = "/s/#{current_tenant.slug}"
        storefront_url = Social::Urls.storefront(current_tenant)
        whatsapp_url = whatsapp_url(current_tenant, product, variant)
        instagram_direct_url = instagram_direct_url(current_tenant)
        instagram_profile_url = instagram_profile_url(current_tenant)

        payload(
          found: true,
          product_id: product.id,
          product_name: product.name,
          sku: variant&.sku,
          branch_id: effective_branch_id,
          tenant_slug: current_tenant.slug,
          storefront_path: storefront_path,
          storefront_url: storefront_url,
          whatsapp_url: whatsapp_url,
          whatsapp_phone: current_tenant.whatsapp_phone,
          instagram_direct_url: instagram_direct_url,
          instagram_profile_url: instagram_profile_url,
          instagram_handle: current_tenant.instagram_handle,
          instagram_direct: {
            handle: current_tenant.instagram_handle,
            url: instagram_direct_url,
            profile_url: instagram_profile_url
          }
        )
      end

      private

      def whatsapp_url(tenant, product, variant)
        return nil if tenant.whatsapp_phone.blank?

        message =
          if variant.present?
            I18n.t("storefront.inquiry.whatsapp_message", product: product.name, sku: variant.sku)
          else
            I18n.t("storefront.inquiry.whatsapp_greeting", store: tenant.name)
          end
        "https://wa.me/#{tenant.whatsapp_phone}?text=#{ERB::Util.url_encode(message)}"
      end

      def instagram_direct_url(tenant)
        return nil if tenant.instagram_handle.blank?

        "https://ig.me/m/#{ERB::Util.url_encode(tenant.instagram_handle)}"
      end

      def instagram_profile_url(tenant)
        return nil if tenant.instagram_handle.blank?

        "https://instagram.com/#{tenant.instagram_handle}"
      end
    end
  end
end
