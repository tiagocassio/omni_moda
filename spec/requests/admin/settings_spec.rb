# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin settings", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", name: "Loja Configurações") }
  let(:owner) { create(:user, email: "owner@example.com", password: "password123", name: "Owner") }
  let(:manager) { create(:user, email: "manager@example.com", password: "password123", name: "Manager") }
  let(:sales) { create(:user, email: "sales@example.com", password: "password123", name: "Sales") }

  before do
    host! "demo.example.com"
    create_membership(tenant: tenant, user: owner, role: "owner")
    create_membership(tenant: tenant, user: manager, role: "branch_manager")
    create_membership(tenant: tenant, user: sales, role: "sales_attendant")
  end

  def sign_in(user)
    post session_path, params: { email: user.email, password: "password123" }
  end

  it "shows the settings form for owners and masks saved credentials" do
    within_tenant(tenant) do
      tenant.update!(
        payment_provider: "validapay",
        validapay_client_id: "saved-client-id",
        validapay_client_secret: "saved-client-secret",
        validapay_webhook_secret: "saved-webhook-secret"
      )
    end
    sign_in(owner)

    get admin_settings_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Configurações", "ValidaPay", "Configurado — deixe em branco para manter")
    expect(response.body).to include("/webhooks/payments/pix/demo")
    expect(response.body).not_to include("saved-client-id", "saved-client-secret", "saved-webhook-secret")
  end

  it "updates the provider and ValidaPay credentials via the command bus" do
    sign_in(owner)

    patch admin_settings_path, params: {
      tenant: {
        payment_provider: "validapay",
        validapay_client_id: "client-new",
        validapay_client_secret: "secret-new",
        validapay_webhook_secret: "webhook-new"
      }
    }

    expect(response).to redirect_to(admin_settings_path)
    follow_redirect!
    expect(response.body).to include("Configurações de pagamento atualizadas com sucesso.")
    expect(response.body).not_to include("client-new", "secret-new", "webhook-new")
    tenant.reload
    expect(tenant.payment_provider).to eq("validapay")
    expect(tenant.validapay_client_id).to eq("client-new")
    expect(tenant.validapay_client_secret).to eq("secret-new")
    expect(tenant.validapay_webhook_secret).to eq("webhook-new")
  end

  it "preserves saved secrets when the update leaves them blank" do
    within_tenant(tenant) do
      tenant.update!(
        payment_provider: "validapay",
        validapay_client_id: "client-old",
        validapay_client_secret: "secret-old",
        validapay_webhook_secret: "webhook-old"
      )
    end
    sign_in(owner)

    patch admin_settings_path, params: {
      tenant: {
        payment_provider: "validapay",
        validapay_client_id: "",
        validapay_client_secret: "",
        validapay_webhook_secret: ""
      }
    }

    expect(response).to redirect_to(admin_settings_path)
    tenant.reload
    expect(tenant.validapay_client_id).to eq("client-old")
    expect(tenant.validapay_client_secret).to eq("secret-old")
    expect(tenant.validapay_webhook_secret).to eq("webhook-old")
  end

  it "renders localized validation errors for an invalid provider" do
    sign_in(owner)

    patch admin_settings_path, params: { tenant: { payment_provider: "invalid" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("não está incluído na lista")
    expect(tenant.reload.payment_provider).to be_nil
  end

  it "allows branch managers to read settings but not update them" do
    sign_in(manager)

    get admin_settings_path
    expect(response).to have_http_status(:ok)

    patch admin_settings_path, params: { tenant: { payment_provider: "validapay" } }
    expect(response).to redirect_to(root_path)
    expect(tenant.reload.payment_provider).to be_nil
  end

  it "redirects sellers without settings permission" do
    sign_in(sales)

    get admin_settings_path
    expect(response).to redirect_to(root_path)
  end
end
