require "rails_helper"

RSpec.describe Catalog::Commands::UpdateProduct do
  let(:tenant) { create(:tenant) }
  let!(:product) { create(:product, tenant: tenant, name: "Vestido Midi") }
  let!(:variant) { create(:product_variant, product: product, sku: "VEST-001", stock_total: 4) }

  it "updates the product and its nested variants inside the tenant scope" do
    result = within_tenant(tenant) do
      described_class.call(
        product: product,
        attributes: {
          name: "Vestido Midi Atualizado",
          tags_list: "verão, novo",
          product_variants_attributes: {
            "0" => { id: variant.id, sku: "VEST-001", stock_total: "10" }
          }
        }
      )
    end

    expect(result.success).to be(true)

    within_tenant(tenant) do
      product.reload
      expect(product.name).to eq("Vestido Midi Atualizado")
      expect(product.tags).to eq(%w[verão novo])
      expect(product.product_variants.find(variant.id).stock_total).to eq(10)
    end
  end

  it "returns the product with validation errors when invalid" do
    result = within_tenant(tenant) do
      described_class.call(product: product, attributes: { name: "" })
    end

    expect(result.success).to be(false)
    expect(result.product.errors[:name]).to be_present
    expect(within_tenant(tenant) { product.reload.name }).to eq("Vestido Midi")
  end
end
