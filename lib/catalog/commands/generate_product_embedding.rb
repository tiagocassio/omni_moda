# frozen_string_literal: true

module Catalog
  module Commands
    class GenerateProductEmbedding < ApplicationCommand
      Result = Data.define(:success, :product)

      def initialize(product:)
        @product = product
      end

      def call
        text = @product.embedding_text
        return Result.new(success: false, product: @product) if text.blank?

        embedding = Ai::EmbeddingService.call(text)
        success = false

        write_transaction do
          success = @product.update(embedding: embedding)
          record_embedded_event if success
        end

        Result.new(success: success, product: @product)
      end

      private

      def record_embedded_event
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::PRODUCT_EMBEDDING_GENERATED,
          aggregate_type: "Product",
          aggregate_id: @product.id,
          payload: { product_id: @product.id }
        )
      end
    end
  end
end
