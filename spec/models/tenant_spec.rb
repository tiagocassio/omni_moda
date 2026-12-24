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
end
