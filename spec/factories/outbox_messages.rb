# frozen_string_literal: true

FactoryBot.define do
  factory :outbox_message do
    tenant
    domain_event_id { SecureRandom.uuid }
    topic { OmniModa::KafkaTopics::DOMAIN_OUTBOX }
    event_type { OmniModa::KafkaTopics::DOMAIN_OUTBOX }
    payload { { event_id: domain_event_id } }
    status { "pending" }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant) { instance.save! }
    end
  end
end
