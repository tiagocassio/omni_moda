require "rails_helper"

RSpec.describe "Public storefront", type: :request do
  let!(:tenant) do
    create(:tenant, slug: "demo", name: "Loja Demo",
                    whatsapp_phone: "5511999999999", instagram_handle: "loja.demo",
                    bio: "Moda feminina com atendimento pelo WhatsApp e Direct.")
  end
  let!(:dress) { create(:product, tenant: tenant, name: "Vestido Floral", category: "Vestidos") }
  let!(:dress_variant) do
    create(:product_variant, product: dress, sku: "VEST-001", color: "Preto", size: "M",
                             price_cents: 15_990, stock_total: 4, stock_reserved: 1)
  end
  let!(:sold_out_product) { create(:product, tenant: tenant, name: "Conjunto Alfaiataria", category: "Conjuntos") }
  let!(:sold_out_variant) do
    create(:product_variant, :sold_out, product: sold_out_product, sku: "CJT-001", size: "M")
  end
  let!(:inactive_product) { create(:product, :inactive, tenant: tenant, name: "Produto Inativo", category: "Inativos") }
  let!(:other_product) { create(:product, tenant: create(:tenant, slug: "other"), name: "Produto de Outra Loja") }

  before { host! "example.com" }

  def card_for(name)
    Nokogiri::HTML(response.body).at_xpath("//article[.//h2[contains(normalize-space(.), '#{name}')]]")
  end

  it "renders the storefront without login with only active products of this store" do
    get storefront_path("demo")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Loja Demo")
    expect(response.body).to include("Moda feminina")
    expect(response.body).to include("@loja.demo")
    expect(card_for("Vestido Floral")).to be_present
    expect(card_for("Conjunto Alfaiataria")).to be_present
    expect(card_for("Produto Inativo")).to be_nil
    expect(card_for("Produto de Outra Loja")).to be_nil
  end

  it "shows the Highlight-style category tabs for active categories" do
    get storefront_path("demo")

    body = Nokogiri::HTML(response.body)
    tabs = body.css("[data-category-filter-target='tab']").map { |tab| tab["data-category"] }

    expect(tabs).to include("all", "Vestidos", "Conjuntos")
    expect(tabs).not_to include("Inativos")
    expect(response.body).to include("category-filter")
  end

  it "shows Disponível and Esgotado badges from stock_total - stock_reserved" do
    get storefront_path("demo")

    expect(card_for("Vestido Floral").text).to include("Disponível")
    expect(card_for("Vestido Floral").text).not_to include("Esgotado")
    expect(card_for("Conjunto Alfaiataria").text).to include("Esgotado")
  end

  it "updates the badge to Esgotado when all stock becomes reserved" do
    within_tenant(tenant) { dress_variant.update!(stock_reserved: 4) }

    get storefront_path("demo")

    expect(card_for("Vestido Floral").text).to include("Esgotado")
    expect(card_for("Vestido Floral").text).not_to include("Disponível")
  end

  it "renders the drawer with variant selection and WhatsApp/Instagram CTAs including the SKU" do
    get storefront_path("demo")

    card = card_for("Vestido Floral")
    expect(card.at_css("dialog[data-product-drawer-target='dialog']")).to be_present

    whatsapp_link = card.at_css("a[data-product-drawer-target='whatsapp']")
    expect(whatsapp_link["href"]).to start_with("https://wa.me/5511999999999?text=")
    expect(CGI.unescape(whatsapp_link["href"])).to include("Vestido Floral", "VEST-001")

    instagram_link = card.at_css("a[data-product-drawer-target='instagram']")
    expect(instagram_link["href"]).to eq("https://ig.me/m/loja.demo")

    option = card.at_css("input[data-product-drawer-target='option']")
    expect(option["data-sku"]).to eq("VEST-001")
    expect(option["data-price"]).to eq("R$ 159,90")
    expect(option["data-available"]).to eq("3")
    expect(option["data-in-stock"]).to eq("true")

    expect(card.text).to include("Copiar SKU")
    expect(card.text).to include("VEST-001")
  end

  it "disables sold out variants in the drawer" do
    get storefront_path("demo")

    option = card_for("Conjunto Alfaiataria").at_css("input[data-product-drawer-target='option']")

    expect(option["disabled"]).to be_present
    expect(option["data-in-stock"]).to eq("false")
    expect(option["checked"]).to be_present
  end

  it "shows unavailable CTA labels when the store has no WhatsApp or Instagram configured" do
    within_tenant(tenant) { tenant.update!(whatsapp_phone: nil, instagram_handle: nil) }

    get storefront_path("demo")

    expect(response.body).to include("WhatsApp não configurado")
    expect(response.body).to include("Instagram não configurado")
  end

  it "returns 404 for an unknown store slug" do
    get storefront_path("does-not-exist")

    expect(response).to have_http_status(:not_found)
    expect(response.body).to include("Loja não encontrada")
  end

  it "also works when accessed from a store subdomain" do
    host! "demo.example.com"

    get storefront_path("demo")

    expect(response).to have_http_status(:ok)
    expect(card_for("Vestido Floral")).to be_present
    expect(card_for("Produto de Outra Loja")).to be_nil
  end
end
