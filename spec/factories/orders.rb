# frozen_string_literal: true

FactoryBot.define do
  factory :order do
    tenant
    branch { association :branch, tenant: tenant }
    conversation { nil }
    stock_reservation { nil }
    sequence(:code) { |n| "ORD-FX#{n}" }
    customer_name { "Ana Souza" }
    customer_contact { "5511999990000" }
    channel { "storefront" }
    status { "pending_payment" }
    subtotal_cents { 12_990 }
    total_cents { 12_990 }
    paid_at { nil }
    metadata { {} }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant, scope: "tenant") { instance.save! }
    end

    trait :paid do
      status { "paid" }
      paid_at { Time.current }
    end

    trait :cancelled do
      status { "cancelled" }
    end

    trait :expired do
      status { "expired" }
    end
  end
end
