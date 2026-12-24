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
        end

        Result.new(success: success, product: @product)
      rescue ActiveRecord::RecordNotUnique
        @product.errors.add(:slug, :taken)
        Result.new(success: false, product: @product)
      end
    end
  end
end
