module Catalog
  # Regenerates products.embedding from the product's searchable fields.
  # Runs inside the tenant context because products is protected by RLS.
  class GenerateProductEmbeddingJob < ApplicationJob
    queue_as :default

    retry_on Ai::EmbeddingService::Error, wait: :polynomially_longer, attempts: 3

    def perform(product_id, tenant_id)
      tenant = Tenant.find_by(id: tenant_id)
      return if tenant.nil?

      OmniModa::TenantContext.with(tenant) do
        product = Product.find_by(id: product_id)
        next if product.nil?

        CommandBus.dispatch(Catalog::Commands::GenerateProductEmbedding, product: product)
      end
    end
  end
end
