# frozen_string_literal: true

FactoryBot.define do
  factory :payment_integration do
    provider { "validapay" }
    active { true }
    settings { {} }
    credentials do
      {
        "client_id" => "client-test",
        "client_secret" => "secret-test",
        "webhook_secret" => "webhook-test"
      }
    end

    trait :stub do
      provider { "stub" }
      credentials { {} }
    end

    trait :validapay do
      provider { "validapay" }
    end

    trait :inactive do
      active { false }
    end
  end
end
