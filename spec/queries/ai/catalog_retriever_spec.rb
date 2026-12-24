# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ai::CatalogRetriever do
  let(:tenant) { create(:tenant, slug: "store-retriever") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:other_branch) { create(:branch, tenant: tenant, name: "Filial Retriever", slug: "filial-retriever") }

  def ask(**kwargs)
    QueryBus.ask(described_class, tenant: tenant, **kwargs)
  end

  describe "exact matches" do
    let!(:product) { create(:product, tenant: tenant, name: "Vestido Midi Floral", category: "Vestidos", tags: %w[floral verao]) }
    let!(:variant) do
      create(:product_variant, product: product, branch: branch, sku: "VEST-001", color: "Rosa", size: "M",
             stock_total: 5, stock_reserved: 2, price_cents: 15990)
    end

    it "resolves an exact SKU within the branch" do
      result = within_tenant(tenant, branch: branch) do
        ask(sku: "vest-001", branch: branch)
      end

      expect(result.exact_match).to be(true)
      expect(result.match_type).to eq("sku")
      expect(result.product.id).to eq(product.id)
      expect(result.variant.id).to eq(variant.id)
      expect(result.sku).to eq("VEST-001")
      expect(result.products.map(&:id)).to eq([ product.id ])
    end

    it "extracts a SKU from a natural language query" do
      result = within_tenant(tenant, branch: branch) do
        ask(query: "Quero o vestido SKU: VEST-001", branch: branch)
      end

      expect(result.exact_match).to be(true)
      expect(result.product.id).to eq(product.id)
    end

    it "does not expose an exact match from another tenant" do
      other_tenant = create(:tenant, slug: "other-retriever")
      other_branch = within_tenant(other_tenant) { other_tenant.headquarters_branch }
      other_product = create(:product, tenant: other_tenant, name: "Vestido Exclusivo")
      create(:product_variant, product: other_product, branch: other_branch, sku: "OTHER-999")

      result = within_tenant(tenant, branch: branch) do
        ask(sku: "OTHER-999", branch: branch)
      end

      expect(result.exact_match).to be(false)
      expect(result.products).to be_empty
    end

    it "ignores inactive products in exact lookup" do
      within_tenant(tenant, branch: branch) { product.update!(active: false) }

      result = within_tenant(tenant, branch: branch) do
        ask(sku: "VEST-001", branch: branch)
      end

      expect(result.products).to be_empty
    end

    it "resolves instagram_media_id through social_posts" do
      OmniModa::TenantContext.with(tenant, branch: branch) do
        create(:social_post, tenant: tenant, branch: branch, product: product, instagram_media_id: "media-777",
               status: "published", media_type: "image")
      end

      result = within_tenant(tenant, branch: branch) do
        ask(instagram_media_id: "media-777", branch: branch)
      end

      expect(result.exact_match).to be(true)
      expect(result.match_type).to eq("instagram_media_id")
      expect(result.product.id).to eq(product.id)
      expect(result.variant).to be_present
    end

    it "keeps branch awareness when the same SKU exists in two branches" do
      other_variant = create(:product_variant, product: product, branch: other_branch, sku: "VEST-001",
                             color: "Azul", size: "G", stock_total: 1, stock_reserved: 0)

      result = within_tenant(tenant, branch: other_branch) do
        ask(sku: "VEST-001", branch: other_branch)
      end

      expect(result.variant.id).to eq(other_variant.id)
      expect(result.product.product_variants.map(&:id)).to eq([ other_variant.id ])
    end
  end

  describe "hybrid semantic and keyword search" do
    let!(:dress) do
      create(:product, tenant: tenant, name: "Vestido Floral Verão", description: "Leve e confortável",
             category: "Vestidos", tags: %w[floral verao])
    end
    let!(:pants) do
      create(:product, tenant: tenant, name: "Calça Jeans Reta", description: "Denim clássico",
             category: "Calças", tags: %w[jeans])
    end
    let!(:inactive) do
      create(:product, :inactive, tenant: tenant, name: "Vestido Antigo", description: "Fora de linha",
             category: "Vestidos", tags: %w[floral])
    end

    before do
      within_tenant(tenant, branch: branch) do
        dress.update!(embedding: Ai::EmbeddingService.call("vestido floral verao"))
        pants.update!(embedding: Ai::EmbeddingService.call("calca jeans reta"))
        inactive.update!(embedding: Ai::EmbeddingService.call("vestido floral verao"))
      end
    end

    it "combines vector similarity with full-text and keyword matching while excluding inactive products" do
      result = within_tenant(tenant, branch: branch) do
        ask(query: "vestido floral", branch: branch, limit: 5)
      end

      expect(result.match_type).to eq("hybrid")
      expect(result.products.map(&:id)).to include(dress.id)
      expect(result.products.map(&:id)).not_to include(inactive.id)
      expect(result.products.first.id).to eq(dress.id)
    end

    it "filters by category" do
      result = within_tenant(tenant, branch: branch) do
        ask(query: "vestido floral", category: "Vestidos", branch: branch)
      end

      expect(result.products.map(&:id)).to eq([ dress.id ])
    end

    it "never leaks products from another tenant" do
      other_tenant = create(:tenant, slug: "other-hybrid")
      other_product = create(:product, tenant: other_tenant, name: "Vestido Floral Outra Loja")
      within_tenant(other_tenant) do
        other_product.update!(embedding: Ai::EmbeddingService.call("vestido floral"))
      end

      result = within_tenant(tenant, branch: branch) do
        ask(query: "vestido floral", branch: branch)
      end

      expect(result.products.map(&:id)).not_to include(other_product.id)
    end

    it "returns no results when the tenant context is missing" do
      result = described_class.call(tenant: tenant, query: "vestido floral")

      expect(result.products).to be_empty
      expect(result.match_type).to eq("none")
    end
  end
end
