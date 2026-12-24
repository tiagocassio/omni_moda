# frozen_string_literal: true

module OmniModa
  module KafkaTopics
    DOMAIN_OUTBOX = "domain-outbox"

    PRODUCT_CREATED = "product-created"
    PRODUCT_UPDATED = "product-updated"
    PRODUCT_DESTROYED = "product-destroyed"
    PRODUCT_VARIANT_STOCK_ADJUSTED = "product-variant-stock-adjusted"
    PRODUCT_EMBEDDING_GENERATED = "product-embedding-generated"

    SOCIAL_POST_CREATED = "social-post-created"
    SOCIAL_POST_RETRY_REQUESTED = "social-post-retry-requested"
    SOCIAL_HIGHLIGHT_PINNED = "social-highlight-pinned"
    SOCIAL_POST_PUBLISHED = "social-post-published"
    SOCIAL_POST_FAILED = "social-post-failed"

    ALL = [
      DOMAIN_OUTBOX,
      PRODUCT_CREATED,
      PRODUCT_UPDATED,
      PRODUCT_DESTROYED,
      PRODUCT_VARIANT_STOCK_ADJUSTED,
      PRODUCT_EMBEDDING_GENERATED,
      SOCIAL_POST_CREATED,
      SOCIAL_POST_RETRY_REQUESTED,
      SOCIAL_HIGHLIGHT_PINNED,
      SOCIAL_POST_PUBLISHED,
      SOCIAL_POST_FAILED
    ].freeze

    module_function

    def topic_for(event_type)
      event_type.to_s
    end
  end
end
