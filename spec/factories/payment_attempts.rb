# frozen_string_literal: true

FactoryBot.define do
  factory :payment_attempt do
    order
    tenant { order.tenant }
    branch { order.branch }
    payment_integration { association :payment_integration, :stub }
    pix_payment { nil }
    payment_method { "pix" }
    provider { "stub" }
    status { "pending" }
    started_at { Time.current }
    metadata { {} }

    trait :succeeded do
      status { "succeeded" }
      finished_at { Time.current }
    end

    trait :failed do
      status { "failed" }
      error_code { "network_error" }
      finished_at { Time.current }
    end

    trait :unknown do
      status { "unknown" }
      error_code { "timeout" }
      finished_at { Time.current }
    end

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant, branch: instance.branch, scope: "tenant") { instance.save! }
    end
  end
end
