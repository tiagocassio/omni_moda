# frozen_string_literal: true

module Catalog
  module Commands
    class AdjustVariantStock < ApplicationCommand
      Result = Data.define(:success, :variant)

      def initialize(variant:, stock_total:)
        @variant = variant
        @stock_total = stock_total
      end

      def call
        new_total = Integer(@stock_total.to_s, exception: false)
        Catalog::Errors::InvalidStockError.raise!(:invalid_value) if new_total.nil?

        success = false

        write_transaction do
          success = @variant.update(stock_total: new_total)
          record_adjusted_event if success
        end

        Result.new(success: success, variant: @variant)
      rescue ActiveRecord::RecordNotUnique
        @variant.errors.add(:stock_total, :taken)
        Result.new(success: false, variant: @variant)
      end

      private

      def record_adjusted_event
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::PRODUCT_VARIANT_STOCK_ADJUSTED,
          aggregate_type: "ProductVariant",
          aggregate_id: @variant.id,
          payload: {
            variant_id: @variant.id,
            product_id: @variant.product_id,
            sku: @variant.sku,
            stock_total: @variant.stock_total,
            stock_reserved: @variant.stock_reserved
          }
        )
      end
    end
  end
end
