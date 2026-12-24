# frozen_string_literal: true

FactoryBot.define do
  factory :social_post do
    tenant
    product { association :product, tenant: tenant }
    media_type { "image" }
    status { "draft" }
    caption { "Check out the new product!" }

    # social_posts live behind RLS, so inserts must happen inside a tenant context.
    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant) { instance.save! }
    end

    trait :stories do
      media_type { "stories" }
    end

    trait :published do
      status { "published" }
      sequence(:instagram_media_id) { |n| "ig-media-#{n}" }
      permalink { "https://www.instagram.com/p/stub/" }
      published_at { Time.current }
    end

    trait :failed do
      status { "failed" }
      error_message { "Instagram API error" }
    end
  end
end
