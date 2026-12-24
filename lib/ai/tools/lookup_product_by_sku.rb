# frozen_string_literal: true

module Ai
  module Tools
    class LookupProductBySku < BaseTool
      def call
        sku = options[:sku].to_s.strip.presence
        raise InvalidArgumentsError, "sku is required" if sku.blank?

        current_tenant = require_tenant!
        result = QueryBus.ask(
          Ai::CatalogRetriever,
          tenant: current_tenant,
          branch: branch,
          branch_id: branch_id_option,
          sku: sku,
          scope: current_tenant.products.active
        )
        product = result.product
        if product.nil?
          return payload(found: false, sku: sku.upcase, variants: [])
        end

        variant = result.variant || product.product_variants.find(&:in_stock?) || product.product_variants.first
        payload(
          found: true,
          product_id: product.id,
          product_name: product.name,
          product_slug: product.slug,
          category: product.category,
          tags: product.tags,
          price_range_brl: price_range_brl(product.product_variants.map(&:price_cents).compact),
          sku: variant&.sku || sku.upcase,
          color: variant&.color,
          size: variant&.size,
          price_cents: variant&.price_cents,
          price: variant ? ProductVariant.format_brl(variant.price_cents) : nil,
          price_brl: variant ? ProductVariant.format_brl(variant.price_cents) : nil,
          stock_total: variant&.stock_total,
          stock_reserved: variant&.stock_reserved,
          available_stock: variant&.available_stock.to_i,
          in_stock: variant&.in_stock? || false,
          branch_id: variant&.branch_id,
          variants: product.product_variants.map { |item| variant_payload(item) },
          storefront_path: "/s/#{current_tenant.slug}"
        )
      end
    end
  end
end
