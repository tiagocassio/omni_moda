require "rails_helper"

RSpec.describe Social::CaptionBuilder do
  let(:tenant) { create(:tenant, slug: "demo") }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Midi") }

  around do |example|
    saved = ENV["STOREFRONT_BASE_URL"]
    ENV["STOREFRONT_BASE_URL"] = "https://loja.example.test"
    example.run
  ensure
    saved.nil? ? ENV.delete("STOREFRONT_BASE_URL") : ENV["STOREFRONT_BASE_URL"] = saved
  end

  it "builds a caption with name, price range, available sizes and the storefront URL" do
    create(:product_variant, product: product, sku: "VEST-P", size: "P", price_cents: 15_990, stock_total: 3)
    create(:product_variant, product: product, sku: "VEST-M", size: "M", price_cents: 18_990, stock_total: 2)
    create(:product_variant, product: product, sku: "VEST-G", size: "G", price_cents: 15_990,
                             stock_total: 1, stock_reserved: 1)

    caption = within_tenant(tenant) { described_class.call(product: product, tenant: tenant) }
    lines = caption.lines.map(&:strip)

    expect(lines).to include("Vestido Midi")
    expect(lines).to include("Preço: R$ 159,90 – R$ 189,90")
    expect(lines).to include("Tamanhos disponíveis: P, M")
    expect(lines).to include("Confira na vitrine: https://loja.example.test/s/demo")
    expect(caption).not_to include("Tamanhos disponíveis: P, M, G")
  end

  it "omits the sizes line when every variant is sold out" do
    create(:product_variant, product: product, sku: "VEST-P", size: "P", price_cents: 15_990,
                             stock_total: 1, stock_reserved: 1)

    caption = within_tenant(tenant) { described_class.call(product: product, tenant: tenant) }

    expect(caption).to include("Preço: R$ 159,90")
    expect(caption).not_to include("Tamanhos disponíveis")
  end
end
