# frozen_string_literal: true

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = {
      "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "localhost:29093")
    }
    config.client_id = "omni_moda"
    config.consumer_persistence = !Rails.env.development?
  end

  routes.draw do
    topic OmniModa::KafkaTopics::DOMAIN_OUTBOX do
      consumer DomainOutboxConsumer
    end

    topic OmniModa::KafkaTopics::PLATFORM_EVENT do
      consumer PlatformEventConsumer
    end

    [
      OmniModa::KafkaTopics::PRODUCT_CREATED,
      OmniModa::KafkaTopics::PRODUCT_UPDATED,
      OmniModa::KafkaTopics::PRODUCT_DESTROYED,
      OmniModa::KafkaTopics::PRODUCT_VARIANT_STOCK_ADJUSTED,
      OmniModa::KafkaTopics::PRODUCT_EMBEDDING_GENERATED,
      OmniModa::KafkaTopics::SOCIAL_POST_CREATED,
      OmniModa::KafkaTopics::SOCIAL_POST_RETRY_REQUESTED,
      OmniModa::KafkaTopics::SOCIAL_HIGHLIGHT_PINNED,
      OmniModa::KafkaTopics::SOCIAL_POST_PUBLISHED,
      OmniModa::KafkaTopics::SOCIAL_POST_FAILED
    ].each do |topic_name|
      topic topic_name do
        consumer DomainEventConsumer
      end
    end
  end
end

if defined?(Karafka::Web) && Karafka::Web.respond_to?(:setup)
  Karafka::Web.setup do |config|
    config.ui.sessions.secret = Rails.application.secret_key_base
  end

  Karafka::Web.enable! if Rails.env.development?
end
