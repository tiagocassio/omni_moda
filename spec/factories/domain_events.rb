# frozen_string_literal: true

FactoryBot.define do
  factory :domain_event do
    tenant
    aggregate_type { "Product" }
    aggregate_id { 1 }
    event_type { OmniModa::KafkaTopics::PRODUCT_CREATED }
    payload { { product_id: aggregate_id } }
    metadata { {} }
    occurred_at { Time.current }
    version { 1 }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant) { instance.save! }
    end
  end
end
