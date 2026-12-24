module Social
  # Builds the default Instagram caption for a product: name, price range,
  # available sizes and the public Link-in-Bio storefront URL.
  class CaptionBuilder
    def self.call(product:, tenant:)
      new(product: product, tenant: tenant).call
    end

    def initialize(product:, tenant:)
      @product = product
      @tenant = tenant
    end

    def call
      lines = [ @product.name ]
      lines << I18n.t("social.captions.price", price: @product.display_price_brl)

      sizes = available_sizes
      lines << I18n.t("social.captions.available_sizes", sizes: sizes.join(", ")) if sizes.any?

      lines << I18n.t("social.captions.storefront_link", url: Social::Urls.storefront(@tenant))
      lines.join("\n")
    end

    private

    def available_sizes
      @product.product_variants.select(&:in_stock?).filter_map(&:size).uniq
    end
  end
end
