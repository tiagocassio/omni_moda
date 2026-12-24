require "rails_helper"

RSpec.describe "Tenant RLS isolation", type: :model do
  before do
    bypasses = ActiveRecord::Base.connection.select_value(
      "SELECT rolbypassrls FROM pg_roles WHERE rolname = current_user"
    )
    skip "DB role bypasses RLS (use omni_moda_app in test, not postgres superuser)" if bypasses == true || bypasses == "t"
  end

  let(:tenant_a) { create(:tenant, slug: "store-a") }
  let(:tenant_b) { create(:tenant, slug: "store-b") }
  let(:user_a) { create(:user) }
  let(:user_b) { create(:user) }
  let!(:membership_a) { create_membership(tenant: tenant_a, user: user_a, role: "owner") }
  let!(:membership_b) { create_membership(tenant: tenant_b, user: user_b, role: "staff") }
  let!(:product_a) { create(:product, tenant: tenant_a, name: "Vestido A") }
  let!(:product_b) { create(:product, tenant: tenant_b, name: "Vestido B") }
  let!(:variant_a) { create(:product_variant, product: product_a, sku: "SKU-A") }
  let!(:variant_b) { create(:product_variant, product: product_b, sku: "SKU-B") }
  let!(:post_a) { create(:social_post, tenant: tenant_a, product: product_a, instagram_media_id: "media-a") }
  let!(:post_b) { create(:social_post, tenant: tenant_b, product: product_b, instagram_media_id: "media-b") }
  let!(:event_a) { create(:domain_event, tenant: tenant_a, aggregate_id: SecureRandom.uuid) }
  let!(:event_b) { create(:domain_event, tenant: tenant_b, aggregate_id: SecureRandom.uuid) }
  let!(:outbox_a) { create(:outbox_message, tenant: tenant_a) }
  let!(:outbox_b) { create(:outbox_message, tenant: tenant_b) }

  it "prevents cross-tenant reads on every tenant table" do
    within_tenant(tenant_a) do
      expect(Membership.pluck(:id)).to eq([ membership_a.id ])
      expect(Product.pluck(:id)).to eq([ product_a.id ])
      expect(ProductVariant.pluck(:id)).to eq([ variant_a.id ])
      expect(SocialPost.pluck(:id)).to eq([ post_a.id ])
      expect(DomainEvent.pluck(:id)).to eq([ event_a.id ])
      expect(OutboxMessage.pluck(:id)).to eq([ outbox_a.id ])
    end

    within_tenant(tenant_b) do
      expect(Membership.pluck(:id)).to eq([ membership_b.id ])
      expect(Product.pluck(:id)).to eq([ product_b.id ])
      expect(ProductVariant.pluck(:id)).to eq([ variant_b.id ])
      expect(SocialPost.pluck(:id)).to eq([ post_b.id ])
      expect(DomainEvent.pluck(:id)).to eq([ event_b.id ])
      expect(OutboxMessage.pluck(:id)).to eq([ outbox_b.id ])
    end
  end

  it "fails closed without a tenant context" do
    expect(Membership.count).to eq(0)
    expect(Product.count).to eq(0)
    expect(ProductVariant.count).to eq(0)
    expect(SocialPost.count).to eq(0)
    expect(DomainEvent.count).to eq(0)
    expect(OutboxMessage.count).to eq(0)
  end

  it "rejects inserting rows for another tenant" do
    expect do
      within_tenant(tenant_a) do
        Product.create!(tenant: tenant_b, name: "Intruso")
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "rejects moving a product to another tenant" do
    expect do
      within_tenant(tenant_a) { product_a.update_column(:tenant_id, tenant_b.id) }
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "rejects moving a membership to another tenant" do
    expect do
      within_tenant(tenant_a) { membership_a.update_column(:tenant_id, tenant_b.id) }
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "does not allow deleting rows of another tenant" do
    deleted = within_tenant(tenant_a) do
      [
        Product.where(id: product_b.id).delete_all,
        ProductVariant.where(id: variant_b.id).delete_all,
        SocialPost.where(id: post_b.id).delete_all,
        DomainEvent.where(id: event_b.id).delete_all,
        OutboxMessage.where(id: outbox_b.id).delete_all
      ]
    end

    expect(deleted).to eq([ 0, 0, 0, 0, 0 ])
    within_tenant(tenant_b) do
      expect(Product.exists?(product_b.id)).to be(true)
      expect(ProductVariant.exists?(variant_b.id)).to be(true)
      expect(SocialPost.exists?(post_b.id)).to be(true)
      expect(DomainEvent.exists?(event_b.id)).to be(true)
      expect(OutboxMessage.exists?(outbox_b.id)).to be(true)
    end
  end
end
