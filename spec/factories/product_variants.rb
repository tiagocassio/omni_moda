# frozen_string_literal: true

FactoryBot.define do
  factory :product_variant do
    product
    tenant { product.tenant }
    sequence(:sku) { |n| "SKU-#{n}" }
    color { "Black" }
    size { "M" }
    price_cents { 12990 }
    stock_total { 5 }
    stock_reserved { 0 }

    # Variants live behind RLS, so inserts must happen inside a tenant context.
    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant) { instance.save! }
    end

    trait :sold_out do
      stock_total { 2 }
      stock_reserved { 2 }
    end
  end
end
