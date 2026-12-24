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
        end

        Result.new(success: success, product: @product)
      end
    end
  end
end
