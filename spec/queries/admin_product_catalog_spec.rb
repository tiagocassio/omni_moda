require "rails_helper"

RSpec.describe AdminProductCatalog do
  let!(:tenant) { create(:tenant, slug: "demo") }
  let!(:dress) { create(:product, tenant: tenant, name: "Vestido Midi", category: "Vestidos") }
  let!(:dress_variant) { create(:product_variant, product: dress, sku: "VEST-001") }
  let!(:pants) { create(:product, tenant: tenant, name: "Calça Jeans", category: "Calças") }
  let!(:pants_variant) { create(:product_variant, product: pants, sku: "CAL-777") }
  let!(:inactive) { create(:product, :inactive, tenant: tenant, name: "Vestido Antigo", category: "Vestidos") }
  let!(:other_product) { create(:product, tenant: create(:tenant, slug: "other"), name: "Produto Externo") }

  def call_query(**filters)
    QueryBus.ask(described_class, scope: tenant.products, tenant: tenant, params: filters)
  end

  it "lists every tenant product and its category options" do
    result = within_tenant(tenant) { call_query }

    expect(result.products.map(&:name)).to include("Vestido Midi", "Calça Jeans", "Vestido Antigo")
    expect(result.products.map(&:name)).not_to include("Produto Externo")
    expect(result.categories).to eq(%w[Calças Vestidos])
  end

  it "filters by category" do
    result = within_tenant(tenant) { call_query(category: "Calças") }

    expect(result.products.map(&:name)).to eq([ "Calça Jeans" ])
  end

  it "filters by active status and ignores unknown statuses" do
    active = within_tenant(tenant) { call_query(status: "active") }
    inactive_result = within_tenant(tenant) { call_query(status: "inactive") }
    unknown = within_tenant(tenant) { call_query(status: "bogus") }

    expect(active.products.map(&:name)).to contain_exactly("Vestido Midi", "Calça Jeans")
    expect(inactive_result.products.map(&:name)).to eq([ "Vestido Antigo" ])
    expect(unknown.products.map(&:name)).to contain_exactly("Vestido Midi", "Calça Jeans", "Vestido Antigo")
  end

  it "searches by product name, category and variant SKU" do
    by_sku = within_tenant(tenant) { call_query(q: "vest-001") }
    by_name = within_tenant(tenant) { call_query(q: "calça") }
    by_category = within_tenant(tenant) { call_query(q: "vestidos") }

    expect(by_sku.products.map(&:name)).to eq([ "Vestido Midi" ])
    expect(by_name.products.map(&:name)).to eq([ "Calça Jeans" ])
    expect(by_category.products.map(&:name)).to contain_exactly("Vestido Midi", "Vestido Antigo")
  end

  it "binds search values safely, including quotes and SQL metacharacters" do
    create(:product, tenant: tenant, name: "O'Brien Dress", category: "Vestidos")

    quoted = within_tenant(tenant) { call_query(q: "' OR 1=1 --") }
    literal = within_tenant(tenant) { call_query(q: "O'Brien") }

    expect(quoted.products).to be_empty
    expect(literal.products.map(&:name)).to eq([ "O'Brien Dress" ])
  end

  it "fails closed when executed outside a tenant context (RLS)" do
    result = call_query

    expect(result.products).to be_empty
    expect(result.categories).to be_empty
  end
end
