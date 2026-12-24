# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Storefront checkout and reservation", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", name: "Loja Checkout", whatsapp_phone: "5511999999999") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let!(:product) { create(:product, tenant: tenant, name: "Vestido Floral", category: "Vestidos") }
  let!(:variant) do
    create(:product_variant, product: product, branch: branch, sku: "VEST-001", color: "Preto", size: "M",
           price_cents: 15_990, stock_total: 4, stock_reserved: 1)
  end

  before { host! "example.com" }

  def checkout_params(**overrides)
    {
      product_variant_id: variant.id,
      quantity: 2,
      customer_name: "Ana Souza",
      customer_contact: "5511988880000"
    }.merge(overrides)
  end

  it "renders the product drawer with reserve and Pix checkout forms" do
    get storefront_path("demo")

    expect(response).to have_http_status(:ok)
    body = Nokogiri::HTML(response.body)
    checkout_form = body.at_css("form[action='#{storefront_checkout_path("demo")}']")
    expect(checkout_form).to be_present
    expect(checkout_form.at_css("input[name='product_variant_id']")["value"]).to eq(variant.id)
    reserve_form = body.at_css("form[action='#{storefront_reservations_path("demo")}']")
    expect(reserve_form).to be_present
    expect(reserve_form.at_css("input[name='product_variant_id']")["value"]).to eq(variant.id)
    expect(response.body).to include("Separar e pagar no Pix", "Separar peça por 15 minutos")
  end

  it "renders a per-form checkout token that makes duplicate submissions idempotent" do
    get storefront_path("demo")
    body = Nokogiri::HTML(response.body)
    token = body.at_css("form[action='#{storefront_checkout_path("demo")}'] input[name='checkout_token']")["value"]
    expect(token).to be_present

    params = checkout_params.merge(checkout_token: token)
    expect do
      post storefront_checkout_path("demo"), params: params
    end.to change { within_tenant(tenant, branch: branch) { Order.count } }.by(1)
      .and change { within_tenant(tenant, branch: branch) { PixPayment.count } }.by(1)
      .and change { within_tenant(tenant, branch: branch) { StockReservation.count } }.by(1)

    order = within_tenant(tenant, branch: branch) { Order.last }
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(order.code)

    expect do
      post storefront_checkout_path("demo"), params: params
    end.not_to change { within_tenant(tenant, branch: branch) { [ Order.count, PixPayment.count, StockReservation.count ] } }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(order.code)
    within_tenant(tenant, branch: branch) do
      expect(Order.count).to eq(1)
      expect(PixPayment.count).to eq(1)
      expect(DomainEvent.where(event_type: "order.created").count).to eq(1)
      expect(variant.reload.stock_reserved).to eq(3)
    end
  end

  it "creates an order, reservation and Pix payment and renders the copy-paste payload" do
    expect do
      post storefront_checkout_path("demo"), params: checkout_params
    end.to change { within_tenant(tenant, branch: branch) { Order.count } }.by(1)
      .and change { within_tenant(tenant, branch: branch) { PixPayment.count } }.by(1)
      .and change { within_tenant(tenant, branch: branch) { StockReservation.count } }.by(1)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Pix copia e cola", "BR.GOV.BCB.PIX", "Pedido gerado", "Vestido Floral")
    expect(response.body).to include("R$ 319,80")
    expect(response.body).to include('data-controller="countdown"')

    within_tenant(tenant, branch: branch) do
      order = Order.last
      expect(order.code).to be_present
      expect(order.status).to eq("pending_payment")
      expect(order.channel).to eq("storefront")
      expect(order.customer_name).to eq("Ana Souza")
      expect(order.total_cents).to eq(31_980)
      expect(variant.reload.stock_reserved).to eq(3)
      expect(order.pix_payment.external_reference).to start_with("PIX-")
      expect(DomainEvent.where(event_type: "order.created").count).to eq(1)
      expect(response.body).to include(order.code)
    end
  end

  it "accepts nested checkout params and defaults missing customer data" do
    post storefront_checkout_path("demo"), params: {
      checkout: { product_variant_id: variant.id, quantity: 1 }
    }

    expect(response).to have_http_status(:ok)
    within_tenant(tenant, branch: branch) do
      order = Order.last
      expect(order.customer_name).to eq("Cliente da vitrine")
      expect(order.customer_contact).to eq("storefront")
      expect(order.total_cents).to eq(15_990)
    end
  end

  it "creates a standalone reservation through the reserve action" do
    expect do
      post storefront_reservations_path("demo"), params: checkout_params(quantity: 1)
    end.to change { within_tenant(tenant, branch: branch) { StockReservation.count } }.by(1)

    expect(response).to redirect_to(storefront_path("demo"))
    expect(flash[:notice]).to include("VEST-001")
    within_tenant(tenant, branch: branch) do
      reservation = StockReservation.last
      expect(reservation.status).to eq("active")
      expect(variant.reload.stock_reserved).to eq(2)
      expect(reservation.external_customer_reference).to eq("5511988880000")
    end
  end

  it "rejects insufficient stock without creating records" do
    post storefront_checkout_path("demo"), params: checkout_params(quantity: 10)

    expect(response).to redirect_to(storefront_path("demo"))
    expect(flash[:alert]).to include("insufficient stock")
    within_tenant(tenant, branch: branch) do
      expect(Order.count).to eq(0)
      expect(StockReservation.count).to eq(0)
      expect(variant.reload.stock_reserved).to eq(1)
    end
  end

  it "rejects a variant from another store or an inactive product" do
    other_tenant = create(:tenant, slug: "other")
    other_product = create(:product, tenant: other_tenant, name: "Outro")
    other_variant = create(:product_variant, product: other_product, sku: "OTHER-001")

    post storefront_checkout_path("demo"), params: checkout_params(product_variant_id: other_variant.id)
    expect(response).to redirect_to(storefront_path("demo"))
    expect(flash[:alert]).to include("não está disponível")

    within_tenant(tenant) { product.update!(active: false) }
    post storefront_checkout_path("demo"), params: checkout_params
    expect(response).to redirect_to(storefront_path("demo"))

    within_tenant(tenant, branch: branch) { expect(Order.count).to eq(0) }
  end

  it "shows the order status page and returns 404 for unknown orders or stores" do
    post storefront_checkout_path("demo"), params: checkout_params
    order = within_tenant(tenant, branch: branch) { Order.last }

    get storefront_order_path("demo", order.code)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(order.code, "Aguardando pagamento")

    get storefront_order_path("demo", "ORD-UNKNOWN")
    expect(response).to have_http_status(:not_found)

    get storefront_path("missing-store")
    expect(response).to have_http_status(:not_found)
  end
end
