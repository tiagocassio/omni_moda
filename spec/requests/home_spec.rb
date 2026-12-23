require "rails_helper"

RSpec.describe "Home", type: :request do
  it "renders the landing page on the bare domain" do
    get root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("OmniModa")
  end

  it "redirects a store subdomain to login when signed out" do
    create(:tenant, slug: "demo")
    host! "demo.example.com"

    get root_path

    expect(response).to redirect_to(login_path)
  end
end
