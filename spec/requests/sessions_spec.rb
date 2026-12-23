require "rails_helper"

RSpec.describe "Sessions", type: :request do
  let(:tenant) { create(:tenant, slug: "demo") }
  let(:user) { create(:user, email: "owner@example.com", password: "password123") }

  before do
    create_membership(tenant: tenant, user: user, role: "owner")
    host! "demo.example.com"
  end

  it "renders the login page on the store subdomain" do
    get login_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Entrar")
  end

  it "signs in a member and redirects to the dashboard" do
    post session_path, params: { email: "owner@example.com", password: "password123" }

    expect(response).to redirect_to(dashboard_path)

    follow_redirect!
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(tenant.name)
  end

  it "rejects wrong credentials" do
    post session_path, params: { email: "owner@example.com", password: "wrong-password" }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("E-mail ou senha inválidos.")
  end

  it "rejects a user without membership in the store" do
    outsider = create(:user, email: "outsider@example.com", password: "password123")

    post session_path, params: { email: outsider.email, password: "password123" }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("E-mail ou senha inválidos.")
  end

  it "allows a platform super admin to sign in without a membership" do
    admin = create(:user, :admin, email: "admin@example.com", password: "password123")

    post session_path, params: { email: admin.email, password: "password123" }

    expect(response).to redirect_to(dashboard_path)
  end

  it "signs out" do
    post session_path, params: { email: "owner@example.com", password: "password123" }
    delete logout_path

    expect(response).to redirect_to(login_path)

    follow_redirect!
    get dashboard_path
    expect(response).to redirect_to(login_path)
  end

  it "returns 404 for an unknown store subdomain" do
    host! "unknown.example.com"

    get login_path

    expect(response).to have_http_status(:not_found)
  end

  it "returns 404 on the bare domain" do
    host! "example.com"

    get login_path

    expect(response).to have_http_status(:not_found)
  end
end
