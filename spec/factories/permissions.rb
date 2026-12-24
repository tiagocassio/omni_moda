# frozen_string_literal: true

FactoryBot.define do
  factory :permission do
    sequence(:key) { |n| "permission-#{n}" }
    resource { key }
    description { "Permission description" }
  end
end
