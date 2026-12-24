# frozen_string_literal: true

module Catalog
  module Commands
    class CreateProduct < ApplicationCommand
      Result = Data.define(:success, :product)

      def initialize(product:, tenant:)
        @product = product
        @tenant = tenant
      end

      def call
        @product.tenant = @tenant
        success = false

        write_transaction do
          success = @product.save
          record_created_event if success
        end

        Result.new(success: success, product: @product)
      rescue ActiveRecord::RecordNotUnique
        @product.errors.add(:slug, :taken)
        Result.new(success: false, product: @product)
      end

      private

      def record_created_event
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::PRODUCT_CREATED,
          aggregate_type: "Product",
          aggregate_id: @product.id,
          payload: event_payload
        )
      end

      def event_payload
        {
          product_id: @product.id,
          name: @product.name,
          slug: @product.slug,
          category: @product.category,
          active: @product.active,
          tags: @product.tags
        }
      end
    end
  end
end
