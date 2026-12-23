FactoryBot.define do
  factory :tenant do
    sequence(:name) { |n| "Store #{n}" }
    sequence(:slug) { |n| "store-#{n}" }
    whatsapp_driver { "wuzapi" }
  end
end
