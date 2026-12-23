module Catalog
  # Regenerates products.embedding from the product's searchable fields.
  # Runs inside the tenant context because products is protected by RLS.
  class GenerateProductEmbeddingJob < ApplicationJob
    queue_as :default

    retry_on Ai::EmbeddingService::Error, wait: :polynomially_longer, attempts: 3

    def perform(product_id, tenant_id)
      tenant = Tenant.find_by(id: tenant_id)
      return if tenant.nil?

      TenantContext.with_tenant(tenant) do
        product = Product.find_by(id: product_id)
        return if product.nil?

        text = product.embedding_text
        return if text.blank?

        product.update!(embedding: Ai::EmbeddingService.call(text))
      end
    end
  end
end
