# frozen_string_literal: true

FactoryBot.define do
  factory :try_on_consent do
    tenant
    branch { association :branch, tenant: tenant }
    conversation { nil }
    channel { "storefront" }
    sequence(:external_user_id) { |n| "visitor-#{n}" }
    consent_version { "1.0" }
    granted_at { Time.current }
    revoked_at { nil }
    expires_at { 1.year.from_now }
    ip_hash { nil }
    user_agent_hash { nil }
    metadata { {} }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant, scope: "tenant") { instance.save! }
    end

    trait :revoked do
      revoked_at { Time.current }
    end

    trait :expired do
      expires_at { 1.minute.ago }
    end

    trait :whatsapp do
      channel { "whatsapp" }
    end
  end
end
