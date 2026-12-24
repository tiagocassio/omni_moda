require "rails_helper"

RSpec.describe Tenant, type: :model do
  it "normalizes the slug" do
    tenant = build(:tenant, slug: "  My-Store ")

    expect(tenant.slug).to eq("my-store")
  end

  it "requires a valid slug format" do
    expect(build(:tenant, slug: "my store")).not_to be_valid
    expect(build(:tenant, slug: "my_store")).not_to be_valid
    expect(build(:tenant, slug: "-store")).not_to be_valid
    expect(build(:tenant, slug: "my-store")).to be_valid
  end

  it "requires a unique slug" do
    create(:tenant, slug: "demo")

    expect(build(:tenant, slug: "demo")).not_to be_valid
  end

  it "defaults the WhatsApp driver to WuzAPI" do
    tenant = create(:tenant)

    expect(tenant).to be_wuzapi
    expect(tenant.whatsapp_driver).to eq("wuzapi")
  end

  it "accepts the Meta Cloud driver" do
    expect(create(:tenant, whatsapp_driver: "meta_cloud")).to be_meta_cloud
  end

  it "encrypts provider credentials at rest" do
    tenant = create(:tenant, instagram_access_token: "secret-token-123")
    raw_value = Tenant.connection.select_value(
      "SELECT instagram_access_token FROM tenants WHERE id = #{Tenant.connection.quote(tenant.id)}"
    )

    expect(raw_value).not_to include("secret-token-123")
    expect(tenant.reload.instagram_access_token).to eq("secret-token-123")
  end

  it "encrypts WhatsApp and webhook tokens and redacts them from inspect" do
    tenant = create(:tenant, whatsapp_access_token: "whatsapp-secret-123", webhook_verify_token: "verify-secret-123")
    raw_whatsapp = Tenant.connection.select_value(
      "SELECT whatsapp_access_token FROM tenants WHERE id = #{Tenant.connection.quote(tenant.id)}"
    )
    raw_verify = Tenant.connection.select_value(
      "SELECT webhook_verify_token FROM tenants WHERE id = #{Tenant.connection.quote(tenant.id)}"
    )

    expect(raw_whatsapp).not_to include("whatsapp-secret-123")
    expect(raw_verify).not_to include("verify-secret-123")
    expect(tenant.reload.whatsapp_access_token).to eq("whatsapp-secret-123")
    expect(tenant.webhook_verify_token).to eq("verify-secret-123")
    expect(tenant.inspect).not_to include("whatsapp-secret-123")
    expect(tenant.inspect).not_to include("verify-secret-123")
  end

  it "redacts all credential columns from inspect" do
    tenant = create(:tenant, instagram_access_token: "ig-token-secret", instagram_app_secret: "ig-app-secret",
                    whatsapp_access_token: "wa-token-secret", whatsapp_webhook_secret: "wa-webhook-secret")

    expect(tenant.inspect).not_to include("ig-token-secret", "ig-app-secret", "wa-token-secret",
                                          "wa-webhook-secret")
  end
end
