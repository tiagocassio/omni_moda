FactoryBot.define do
  factory :product do
    tenant
    sequence(:name) { |n| "Product #{n}" }
    description { "Comfortable fabric for everyday wear" }
    category { "Dresses" }
    tags { %w[summer party] }
    active { true }

    # Products live behind RLS, so inserts must happen inside a tenant context.
    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant) { instance.save! }
    end

    trait :inactive do
      active { false }
    end
  end
end
