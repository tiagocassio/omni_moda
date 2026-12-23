FactoryBot.define do
  factory :membership do
    tenant
    user
    role { "staff" }

    trait :owner do
      role { "owner" }
    end
  end
end
