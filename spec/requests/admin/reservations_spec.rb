# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin reservations", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", name: "Loja Reservas") }
  let(:owner) { create(:user, email: "owner@example.com", password: "password123", name: "Owner") }
  let(:staff) { create(:user, email: "staff@example.com", password: "password123", name: "Staff") }
  let!(:product) { create(:product, tenant: tenant, name: "Vestido Reserva") }
  let!(:variant) do
    create(:product_variant, product: product, sku: "RES-ADMIN-1", price_cents: 10_990, stock_total: 3, stock_reserved: 1)
  end

  before do
    host! "demo.example.com"
    create_membership(tenant: tenant, user: owner, role: "owner")
    create_membership(tenant: tenant, user: staff, role: "staff")
  end

  def sign_in(user)
    post session_path, params: { email: user.email, password: "password123" }
  end

  it "redirects guests to login" do
    get admin_reservations_path
    expect(response).to redirect_to(login_path)
  end

  it "lists reservations for an authorized user" do
    branch = within_tenant(tenant) { tenant.headquarters_branch }
    create(:stock_reservation, tenant: tenant, branch: branch, product_variant: variant,
           external_customer_reference: "cliente-admin")
    sign_in(owner)

    get admin_reservations_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Peças separadas", "RES-ADMIN-1", "cliente-admin")
  end

  it "allows branch managers to read reservations" do
    sign_in(staff)
    get admin_reservations_path
    expect(response).to have_http_status(:ok)
  end
end
