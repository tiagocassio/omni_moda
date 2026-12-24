# frozen_string_literal: true

module Catalog
  module Commands
    class DestroyProduct < ApplicationCommand
      Result = Data.define(:success, :product)

      def initialize(product:)
        @product = product
      end

      def call
        success = false

        write_transaction do
          success = @product.destroy.present?
          record_destroyed_event if success
        end

        Result.new(success: success, product: @product)
      end

      private

      def record_destroyed_event
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::PRODUCT_DESTROYED,
          aggregate_type: "Product",
          aggregate_id: @product.id,
          payload: {
            product_id: @product.id,
            name: @product.name,
            slug: @product.slug
          }
        )
      end
    end
  end
end
