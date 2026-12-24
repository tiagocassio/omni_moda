# frozen_string_literal: true

FactoryBot.define do
  factory :platform_event do
    aggregate_type { "Platform" }
    aggregate_id { 1 }
    event_type { OmniModa::KafkaTopics::PLATFORM_EVENT }
    payload { {} }
    metadata { {} }
    occurred_at { Time.current }
    version { 1 }
  end
end
