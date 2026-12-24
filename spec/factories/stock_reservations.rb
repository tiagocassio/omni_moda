# frozen_string_literal: true

FactoryBot.define do
  factory :stock_reservation do
    tenant
    branch { association :branch, tenant: tenant }
    product_variant do
      association :product_variant, product: association(:product, tenant: tenant), tenant: tenant, branch: branch
    end
    conversation { nil }
    sequence(:external_customer_reference) { |n| "customer-#{n}" }
    quantity { 1 }
    status { "active" }
    expires_at { 15.minutes.from_now }
    released_at { nil }
    metadata { {} }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant, scope: "tenant") { instance.save! }
    end

    trait :expired do
      status { "expired" }
      released_at { Time.current }
    end

    trait :converted do
      status { "converted" }
    end

    trait :cancelled do
      status { "cancelled" }
      released_at { Time.current }
    end
  end
end
