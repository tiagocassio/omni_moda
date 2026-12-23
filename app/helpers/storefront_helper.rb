module StorefrontHelper
  # Pre-filled WhatsApp link for a specific product variant (SKU included so the
  # AI agent can resolve it with an exact SQL lookup).
  def whatsapp_inquiry_url(tenant, product, variant)
    return nil if tenant.whatsapp_phone.blank? || product.nil? || variant.nil?

    message = t("storefront.inquiry.whatsapp_message", product: product.name, sku: variant.sku)
    "https://wa.me/#{tenant.whatsapp_phone}?text=#{ERB::Util.url_encode(message)}"
  end

  def whatsapp_store_url(tenant)
    return nil if tenant.whatsapp_phone.blank?

    message = t("storefront.inquiry.whatsapp_greeting", store: tenant.name)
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

  def storefront_initials(text)
    text.to_s.split.first(2).map { |word| word.first }.join.upcase
  end

  def product_available_sizes(product)
    product.product_variants.select(&:in_stock?).filter_map(&:size).uniq
  end
end
