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
        end

        Result.new(success: success, product: @product)
      rescue ActiveRecord::RecordNotUnique
        @product.errors.add(:slug, :taken)
        Result.new(success: false, product: @product)
      end
    end
  end
end
