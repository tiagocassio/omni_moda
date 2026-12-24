# frozen_string_literal: true

FactoryBot.define do
  factory :pix_payment do
    order
    tenant { order.tenant }
    branch { order.branch }
    provider { "stub" }
    sequence(:external_reference) { |n| "PIX-FX#{n}" }
    sequence(:transaction_id) { |n| "TXIDFX#{n.to_s.rjust(26, '0')}" }
    qr_code_payload { "00020101021226580014BR.GOV.BCB.PIX0136PIX-FX0104000053039865802BR5913OmniModa6009SAO PAULO6304ABCD" }
    status { "pending" }
    amount_cents { order.total_cents }
    expires_at { 15.minutes.from_now }
    paid_at { nil }
    raw_payload { {} }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant, scope: "tenant") { instance.save! }
    end

    trait :paid do
      status { "paid" }
      paid_at { Time.current }
    end

    trait :expired do
      status { "expired" }
    end
  end
end
