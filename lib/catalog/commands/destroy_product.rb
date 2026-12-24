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
        end

        Result.new(success: success, product: @product)
      end
    end
  end
end
