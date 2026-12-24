# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin orders and reservations", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", name: "Loja Pedidos") }
  let!(:hq) { within_tenant(tenant) { tenant.headquarters_branch } }
  let!(:second_branch) { create(:branch, tenant: tenant, name: "Filial Sul", slug: "filial-sul") }
  let(:owner) { create(:user, email: "owner@example.com", password: "password123", name: "Owner") }
  let(:staff) { create(:user, email: "staff@example.com", password: "password123", name: "Staff") }
  let(:outsider) { create(:user, email: "outsider@example.com", password: "password123", name: "Outsider") }
  let(:sales) { create(:user, email: "sales@example.com", password: "password123", name: "Sales") }
  let!(:product) { create(:product, tenant: tenant, name: "Vestido Pedido") }
  let!(:variant) do
    create(:product_variant, product: product, branch: hq, sku: "PED-001", price_cents: 12_990,
           stock_total: 5, stock_reserved: 0)
  end
  let!(:second_variant) do
    create(:product_variant, product: product, branch: second_branch, sku: "PED-002", price_cents: 9_990,
           stock_total: 2, stock_reserved: 0)
  end

  before do
    host! "demo.example.com"
    create_membership(tenant: tenant, user: owner, role: "owner")
    create_membership(tenant: tenant, user: staff, role: "staff")
    create_membership(tenant: tenant, user: sales, role: "sales_attendant")
    create_membership(tenant: create(:tenant, slug: "other"), user: outsider, role: "owner")
  end

  def sign_in(user, password: "password123")
    post session_path, params: { email: user.email, password: password }
  end

  def create_order!(branch:, variant_record:, quantity: 1, customer_name: "Ana Pedido")
    within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(
        Checkout::Commands::CreateOrderWithPix,
        product_variant: variant_record, tenant: tenant, branch: branch, quantity: quantity,
        customer_name: customer_name, customer_contact: "5511999990000", channel: "admin"
      ).order
    end
  end

  let!(:order) { create_order!(branch: hq, variant_record: variant, quantity: 2, customer_name: "Ana Pedido") }
  let!(:second_order) do
    create_order!(branch: second_branch, variant_record: second_variant, customer_name: "Beatriz Sul")
  end

  it "redirects guests and users from another store to login" do
    get admin_orders_path
    expect(response).to redirect_to(login_path)

    sign_in(outsider)
    get admin_orders_path
    expect(response).to redirect_to(login_path)
  end

  it "lists orders and reservations for an owner with filters" do
    sign_in(owner)

    get admin_orders_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Pedidos e peças separadas", order.code, second_order.code, "PED-001", "PED-002")

    get admin_orders_path, params: { status: "pending_payment", q: "beatriz" }
    expect(response.body).to include(second_order.code)
    expect(response.body).not_to include(order.code)

    get admin_orders_path, params: { branch_id: hq.id }
    expect(response.body).to include(order.code)
    expect(response.body).not_to include(second_order.code)
  end

  it "allows branch managers and sales attendants to read orders" do
    sign_in(staff)
    get admin_orders_path
    expect(response).to have_http_status(:ok)

    sign_in(sales)
    get admin_orders_path
    expect(response).to have_http_status(:ok)
  end

  it "filters by branch RLS for branch-scoped memberships" do
    branch_staff = create(:user, email: "branch@example.com", password: "password123", name: "Branch")
    create_membership(tenant: tenant, user: branch_staff, role: "branch_manager", branches: [ hq ])
    sign_in(branch_staff)

    get admin_orders_path, params: { branch_id: second_branch.id }
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include(second_order.code)
  end

  it "shows order details, items and Pix payment" do
    sign_in(owner)

    get admin_order_path(order)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(order.code, "Ana Pedido", "Vestido Pedido", "PED-001", "BR.GOV.BCB.PIX")
    expect(response.body).to include("Confirmar pagamento", "Cancelar pedido")
  end

  it "confirms payment manually through the command bus idempotently" do
    sign_in(owner)
    payment = within_tenant(tenant, branch: hq) { order.pix_payment }

    patch confirm_payment_admin_order_path(order)
    expect(response).to redirect_to(admin_order_path(order))
    expect(flash[:notice]).to include("confirmado")

    within_tenant(tenant, branch: hq) do
      expect(order.reload.status).to eq("paid")
      expect(payment.reload.status).to eq("paid")
      expect(variant.reload.stock_total).to eq(3)
      expect(variant.stock_reserved).to eq(0)
      expect(DomainEvent.where(event_type: "order.paid").count).to eq(1)
    end

    patch confirm_payment_admin_order_path(order)
    within_tenant(tenant, branch: hq) do
      expect(DomainEvent.where(event_type: "order.paid").count).to eq(1)
      expect(variant.reload.stock_total).to eq(3)
    end
  end

  it "cancels a pending order and releases its reservation" do
    sign_in(owner)
    cancelable = create_order!(branch: hq, variant_record: variant, customer_name: "Cancelável")

    patch cancel_admin_order_path(cancelable), params: { reason: "cliente desistiu" }

    expect(response).to redirect_to(admin_order_path(cancelable))
    expect(flash[:notice]).to include("cancelado")
    within_tenant(tenant, branch: hq) do
      expect(cancelable.reload.status).to eq("cancelled")
      expect(cancelable.stock_reservation.status).to eq("cancelled")
      expect(DomainEvent.where(event_type: "order.cancelled").count).to be >= 1
    end
  end

  it "renders the reservations route for authorized users" do
    sign_in(owner)

    get admin_reservations_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Peças separadas", "PED-001")
  end

  it "denies management actions to a sales attendant" do
    sign_in(sales)
    payment = within_tenant(tenant, branch: hq) { order.pix_payment }

    patch confirm_payment_admin_order_path(order)

    expect(response).to redirect_to(root_path)
    within_tenant(tenant, branch: hq) do
      expect(order.reload.status).to eq("pending_payment")
      expect(payment.reload.status).to eq("pending")
    end
  end

  it "returns 404 for an order from another tenant" do
    other_tenant = create(:tenant, slug: "another")
    other_order = create(:order, tenant: other_tenant, code: "ORD-OTHER")
    sign_in(owner)

    get admin_order_path(other_order)
    expect(response).to have_http_status(:not_found)
  end
end
