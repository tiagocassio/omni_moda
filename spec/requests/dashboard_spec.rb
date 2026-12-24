require "rails_helper"

RSpec.describe "Dashboard", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", name: "Loja Demo") }
  let(:user) { create(:user, name: "Ana", password: "password123") }

  before { host! "demo.example.com" }

  it "redirects guests to the login page" do
    get dashboard_path

    expect(response).to redirect_to(login_path)
  end

  context "when signed in as an owner" do
    before { create_membership(tenant: tenant, user: user, role: "owner") }

    it "shows the store name and role" do
      post session_path, params: { email: user.email, password: "password123" }

      get dashboard_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Loja Demo")
      expect(response.body).to include("Proprietário(a)")
    end
  end

  context "when signed in as a staff member" do
    before { create_membership(tenant: tenant, user: user, role: "staff") }

    it "shows the staff role" do
      post session_path, params: { email: user.email, password: "password123" }

      get dashboard_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Gerente de filial")
    end
  end

  it "denies access to a user who only belongs to another store" do
    create_membership(tenant: tenant, user: user, role: "owner")
    create(:tenant, slug: "other")

    post session_path, params: { email: user.email, password: "password123" }
    host! "other.example.com"
    get dashboard_path

    expect(response).to redirect_to(login_path)
  end

  it "returns 404 for an unknown store subdomain" do
    host! "unknown.example.com"

    post session_path, params: { email: user.email, password: "password123" }

    expect(response).to have_http_status(:not_found)
  end
end
