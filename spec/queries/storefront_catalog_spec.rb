require "rails_helper"

RSpec.describe StorefrontCatalog do
  let!(:tenant) { create(:tenant, slug: "demo") }
  let!(:dress) { create(:product, tenant: tenant, name: "Vestido Floral", category: "Vestidos") }
  let!(:dress_variant) do
    create(:product_variant, product: dress, sku: "VEST-001", price_cents: 15_990,
                             stock_total: 4, stock_reserved: 1)
  end
  let!(:pants) { create(:product, tenant: tenant, name: "Calça Jeans", category: "Calças") }
  let!(:sold_out_variant) do
    create(:product_variant, :sold_out, product: pants, sku: "CAL-001")
  end
  let!(:uncategorized) { create(:product, tenant: tenant, name: "Acessório", category: nil) }
  let!(:inactive) { create(:product, :inactive, tenant: tenant, name: "Produto Inativo", category: "Inativos") }
  let!(:other_product) { create(:product, tenant: create(:tenant, slug: "other"), name: "Produto de Outra Loja") }

  def call_query
    QueryBus.ask(described_class, scope: tenant.products.active, tenant: tenant)
  end

  it "returns only active products of the tenant with categories and the uncategorized flag" do
    result = within_tenant(tenant) { call_query }

    expect(result.products.map(&:name)).to contain_exactly("Vestido Floral", "Calça Jeans", "Acessório")
    expect(result.categories).to eq(%w[Calças Vestidos])
    expect(result.uncategorized).to be(true)
    expect(result.products.find { |product| product.id == dress.id }.product_variants.map(&:available_stock)).to eq([ 3 ])
    expect(result.products.find { |product| product.id == pants.id }.available_stock).to eq(0)
  end

  it "omits the uncategorized tab when every active product has a category" do
    within_tenant(tenant) { uncategorized.update!(category: "Acessórios") }

    result = within_tenant(tenant) { call_query }

    expect(result.uncategorized).to be(false)
    expect(result.categories).to eq(%w[Acessórios Calças Vestidos])
  end

  it "fails closed when executed outside a tenant context (RLS)" do
    result = call_query

    expect(result.products).to be_empty
    expect(result.categories).to be_empty
    expect(result.uncategorized).to be(false)
  end
end
