require "rails_helper"

RSpec.describe Catalog::GenerateProductEmbeddingJob do
  let(:tenant) { create(:tenant) }
  let(:vector) { Array.new(Ai::EmbeddingService.dimensions, 0.25) }
  let!(:product) do
    create(:product, tenant: tenant, name: "Vestido Midi", description: "Tecido leve",
                     category: "Vestidos", tags: %w[verão festa])
  end

  before { clear_enqueued_jobs }

  it "stores the embedding generated from the product text" do
    allow(Ai::EmbeddingService).to receive(:call).and_return(vector)

    described_class.perform_now(product.id, tenant.id)

    expect(Ai::EmbeddingService).to have_received(:call).with(
      "name: Vestido Midi\ndescription: Tecido leve\ncategory: Vestidos\ntags: verão, festa"
    )
    stored = within_tenant(tenant) { product.reload.embedding }
    expect(stored.map(&:to_f)).to eq(vector)
  end

  it "opens the tenant context before touching the product" do
    allow(Ai::EmbeddingService).to receive(:call).and_return(vector)

    expect(OmniModa::TenantContext).to receive(:with).with(tenant).and_call_original
    described_class.perform_now(product.id, tenant.id)
  end

  it "does nothing when the product belongs to another tenant" do
    other_tenant = create(:tenant)
    allow(Ai::EmbeddingService).to receive(:call)

    described_class.perform_now(product.id, other_tenant.id)

    expect(Ai::EmbeddingService).not_to have_received(:call)
  end

  it "does nothing when the product no longer exists" do
    allow(Ai::EmbeddingService).to receive(:call)
    within_tenant(tenant) { product.destroy! }

    described_class.perform_now(product.id, tenant.id)

    expect(Ai::EmbeddingService).not_to have_received(:call)
  end

  it "does nothing when the tenant no longer exists" do
    allow(Ai::EmbeddingService).to receive(:call)

    described_class.perform_now(product.id, 0)

    expect(Ai::EmbeddingService).not_to have_received(:call)
  end

  it "does not enqueue another embedding job when the vector is stored" do
    allow(Ai::EmbeddingService).to receive(:call).and_return(vector)

    expect do
      described_class.perform_now(product.id, tenant.id)
    end.not_to have_enqueued_job(described_class)
  end
end
