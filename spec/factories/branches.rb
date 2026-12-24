# frozen_string_literal: true

FactoryBot.define do
  factory :branch do
    tenant
    sequence(:name) { |n| "Branch #{n}" }
    sequence(:slug) { |n| "branch-#{n}" }
    sequence(:code) { |n| "B#{n}" }
    is_headquarters { false }
    active { true }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant) { instance.save! }
    end
  end
end
