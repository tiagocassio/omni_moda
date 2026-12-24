# frozen_string_literal: true

FactoryBot.define do
  factory :role do
    tenant { nil }
    sequence(:name) { |n| "Role #{n}" }
    sequence(:key) { |n| "role-#{n}" }
    description { "Role description" }
    scope_type { "tenant" }
  end
end
