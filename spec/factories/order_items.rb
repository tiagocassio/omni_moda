# frozen_string_literal: true

FactoryBot.define do
  factory :order_item do
    order
    tenant { order.tenant }
    branch { order.branch }
    product_variant { association :product_variant, product: association(:product, tenant: tenant), tenant: tenant, branch: branch }
    sku_snapshot { product_variant.sku }
    title_snapshot { product_variant.product.name }
    quantity { 1 }
    unit_price_cents { product_variant.price_cents }
    total_price_cents { unit_price_cents * quantity }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant, scope: "tenant") { instance.save! }
    end
  end
end
