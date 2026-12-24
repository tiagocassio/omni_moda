require "rails_helper"

RSpec.describe "Tenant RLS transaction extension" do
  let(:tenant) { create(:tenant) }

  it "persists records created inside TenantContext and lists them on the same connection" do
    OmniModa::TenantContext.with(tenant) do
      product = nil

      ActiveRecord::Base.transaction do
        product = Product.create!(tenant: tenant, name: "Vestido RLS Patch")
      end

      expect(Product.find_by(id: product.id)).to be_present
      expect(Product.pluck(:name)).to include("Vestido RLS Patch")
    end
  end

  it "applies the write scope inside nested command transactions" do
    product = OmniModa::TenantContext.with(tenant) { tenant.products.build(name: "Vestido Comando") }

    expect do
      OmniModa::TenantContext.with(tenant) do
        CommandBus.dispatch(Catalog::Commands::CreateProduct, product: product, tenant: tenant)
      end
    end.to change { within_tenant(tenant) { Product.count } }.by(1)
  end
end
