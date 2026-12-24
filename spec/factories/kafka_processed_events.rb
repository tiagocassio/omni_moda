# frozen_string_literal: true

FactoryBot.define do
  factory :kafka_processed_event do
    event_id { SecureRandom.uuid }
    topic { OmniModa::KafkaTopics::DOMAIN_OUTBOX }
    consumer_group { "omni_moda" }
    processed_at { Time.current }
  end
end
