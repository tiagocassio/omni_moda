require "rails_helper"

RSpec.describe Catalog::Commands::DestroyProduct do
  let(:tenant) { create(:tenant) }
  let!(:product) { create(:product, tenant: tenant) }

  it "destroys the product and its variants inside the tenant scope" do
    create(:product_variant, product: product)

    result = within_tenant(tenant) do
      described_class.call(product: product)
    end

    expect(result.success).to be(true)
    within_tenant(tenant) do
      expect(Product.exists?(product.id)).to be(false)
      expect(ProductVariant.count).to eq(0)
    end
  end
end
