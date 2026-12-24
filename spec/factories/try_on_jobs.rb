# frozen_string_literal: true

FactoryBot.define do
  factory :try_on_job do
    tenant
    branch { association :branch, tenant: tenant }
    try_on_consent { association :try_on_consent, tenant: tenant, branch: branch }
    conversation { nil }
    product { association :product, tenant: tenant }
    product_variant { nil }
    status { "queued" }
    provider { "stub" }
    external_job_id { nil }
    error_message { nil }
    expires_at { 24.hours.from_now }
    deleted_at { nil }
    completed_at { nil }
    metadata { {} }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant, scope: "tenant") { instance.save! }
    end

    trait :processing do
      status { "processing" }
    end

    trait :completed do
      status { "completed" }
      completed_at { Time.current }
    end

    trait :failed do
      status { "failed" }
      error_message { "try-on failed" }
    end

    trait :expired do
      status { "expired" }
      expires_at { 1.minute.ago }
    end

    trait :deleted do
      status { "deleted" }
      deleted_at { Time.current }
    end
  end
end
