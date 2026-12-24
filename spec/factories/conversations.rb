# frozen_string_literal: true

FactoryBot.define do
  factory :conversation do
    tenant
    branch { association :branch, tenant: tenant }
    channel { "whatsapp" }
    status { "open" }
    sequence(:external_user_id) { |n| "user-#{n}" }
    customer_name { "Cliente" }
    unread_count { 0 }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant) { instance.save! }
    end

    trait :instagram do
      channel { "instagram" }
      sequence(:instagram_media_id) { |n| "ig-media-#{n}" }
    end

    trait :handoff do
      status { "handoff" }
    end

    trait :with_variant do
      product_variant { association :product_variant, product: association(:product, tenant: tenant) }
    end
  end
end
