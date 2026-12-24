# frozen_string_literal: true

module Catalog
  module Commands
    class UpdateProduct < ApplicationCommand
      Result = Data.define(:success, :product)

      def initialize(product:, attributes:)
        @product = product
        @attributes = attributes
      end

      def call
        success = false

        write_transaction do
          success = @product.update(@attributes)
          record_updated_event if success
        end

        Result.new(success: success, product: @product)
      rescue ActiveRecord::RecordNotUnique
        @product.errors.add(:slug, :taken)
        Result.new(success: false, product: @product)
      end

      private

      def record_updated_event
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::PRODUCT_UPDATED,
          aggregate_type: "Product",
          aggregate_id: @product.id,
          payload: {
            product_id: @product.id,
            name: @product.name,
            slug: @product.slug,
            category: @product.category,
            active: @product.active,
            tags: @product.tags
          }
        )
      end
    end
  end
end
