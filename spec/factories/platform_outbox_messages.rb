# frozen_string_literal: true

FactoryBot.define do
  factory :platform_outbox_message do
    platform_event_id { SecureRandom.uuid }
    topic { OmniModa::KafkaTopics::PLATFORM_EVENT }
    event_type { OmniModa::KafkaTopics::PLATFORM_EVENT }
    payload { { event_id: platform_event_id } }
    status { "pending" }
  end
end
