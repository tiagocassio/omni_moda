require "rails_helper"

RSpec.describe "Catalog tenant isolation through Row-Level Security" do
  let(:tenant_a) { create(:tenant, slug: "store-a") }
  let(:tenant_b) { create(:tenant, slug: "store-b") }
  let!(:product_a) { create(:product, tenant: tenant_a, name: "Vestido A") }
  let!(:product_b) { create(:product, tenant: tenant_b, name: "Vestido B") }
  let!(:variant_a) { create(:product_variant, product: product_a, sku: "SKU-A") }
  let!(:variant_b) { create(:product_variant, product: product_b, sku: "SKU-B") }

  it "fails closed without a tenant context" do
    expect(Product.count).to eq(0)
    expect(ProductVariant.count).to eq(0)
  end

  it "only exposes products and variants of the current tenant" do
    within_tenant(tenant_a) do
      expect(Product.pluck(:id)).to eq([ product_a.id ])
      expect(ProductVariant.pluck(:id)).to eq([ variant_a.id ])
      expect(Product.find_by(id: product_b.id)).to be_nil
    end

    within_tenant(tenant_b) do
      expect(Product.pluck(:id)).to eq([ product_b.id ])
      expect(ProductVariant.pluck(:id)).to eq([ variant_b.id ])
    end
  end

  it "rejects inserting a product for another tenant" do
    expect do
      within_tenant(tenant_a) do
        Product.create!(tenant: tenant_b, name: "Intruso")
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "rejects inserting a variant for another tenant" do
    expect do
      within_tenant(tenant_a) do
        variant = ProductVariant.new(tenant: tenant_b, product: product_b, sku: "X-1", price_cents: 100)
        variant.save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "rejects moving a product to another tenant" do
    expect do
      within_tenant(tenant_a) { product_a.update!(tenant: tenant_b) }
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "rejects moving a variant to another tenant" do
    expect do
      within_tenant(tenant_a) { variant_a.update_column(:tenant_id, tenant_b.id) }
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "does not allow deleting rows of another tenant" do
    deleted_products = within_tenant(tenant_a) { Product.where(id: product_b.id).delete_all }
    deleted_variants = within_tenant(tenant_a) { ProductVariant.where(id: variant_b.id).delete_all }

    expect(deleted_products).to eq(0)
    expect(deleted_variants).to eq(0)
    expect(within_tenant(tenant_b) { Product.exists?(product_b.id) }).to be(true)
    expect(within_tenant(tenant_b) { ProductVariant.exists?(variant_b.id) }).to be(true)
  end
end
