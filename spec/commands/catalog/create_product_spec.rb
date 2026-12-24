require "rails_helper"

RSpec.describe Catalog::Commands::CreateProduct do
  let(:tenant) { create(:tenant) }

  before { clear_enqueued_jobs }

  def build_product(**attributes)
    tenant.products.build({
      name: "Vestido Midi",
      category: "Vestidos",
      description: "Tecido leve",
      tags_list: "verão, festa"
    }.merge(attributes))
  end

  it "creates the product with nested variants inside the tenant scope" do
    product = build_product(
      product_variants_attributes: {
        "0" => { sku: "VEST-001", color: "Preto", size: "M", price: "159,90", stock_total: "3" }
      }
    )

    result = within_tenant(tenant) do
      CommandBus.dispatch(described_class, product: product, tenant: tenant)
    end

    expect(result.success).to be(true)
    expect(result.product).to be_persisted
    expect(result.product.tenant_id).to eq(tenant.id)
    expect(result.product.tags).to eq(%w[verão festa])

    within_tenant(tenant) do
      expect(result.product.reload.product_variants.map(&:sku)).to eq([ "VEST-001" ])
    end
    expect(Catalog::GenerateProductEmbeddingJob).to have_been_enqueued.with(result.product.id, tenant.id)
  end

  it "returns the product with validation errors when invalid" do
    product = build_product(name: "")

    result = within_tenant(tenant) do
      described_class.call(product: product, tenant: tenant)
    end

    expect(result.success).to be(false)
    expect(result.product).not_to be_persisted
    expect(result.product.errors[:name]).to be_present
  end

  it "translates a concurrent slug collision into a validation error" do
    product = build_product
    allow(product).to receive(:save).and_raise(ActiveRecord::RecordNotUnique.new("duplicate key"))

    result = within_tenant(tenant) do
      described_class.call(product: product, tenant: tenant)
    end

    expect(result.success).to be(false)
    expect(result.product.errors[:slug]).to be_present
  end
end
