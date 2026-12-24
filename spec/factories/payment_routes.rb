# frozen_string_literal: true

FactoryBot.define do
  factory :payment_route do
    payment_integration { association :payment_integration, :stub }
    payment_method { "pix" }
    sequence(:priority) { |n| n }
    enabled { true }
  end
end
