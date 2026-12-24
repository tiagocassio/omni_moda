require "rails_helper"

RSpec.describe Catalog::Commands::GenerateProductEmbedding do
  let(:tenant) { create(:tenant) }
  let(:vector) { Array.new(Ai::EmbeddingService.dimensions, 0.25) }
  let!(:product) do
    create(:product, tenant: tenant, name: "Vestido Midi", description: "Tecido leve",
                     category: "Vestidos", tags: %w[verão festa])
  end

  it "stores the embedding generated from the product text" do
    allow(Ai::EmbeddingService).to receive(:call).and_return(vector)

    result = within_tenant(tenant) do
      described_class.call(product: product)
    end

    expect(result.success).to be(true)
    expect(Ai::EmbeddingService).to have_received(:call).with(
      "name: Vestido Midi\ndescription: Tecido leve\ncategory: Vestidos\ntags: verão, festa"
    )
    expect(within_tenant(tenant) { product.reload.embedding }.map(&:to_f)).to eq(vector)
  end

  it "skips the provider when the searchable text is blank" do
    allow(Ai::EmbeddingService).to receive(:call)
    allow(product).to receive(:embedding_text).and_return("")

    result = within_tenant(tenant) do
      described_class.call(product: product)
    end

    expect(result.success).to be(false)
    expect(Ai::EmbeddingService).not_to have_received(:call)
  end
end
