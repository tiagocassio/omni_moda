require "rails_helper"

RSpec.describe "Social posts tenant isolation through Row-Level Security" do
  let(:tenant_a) { create(:tenant, slug: "store-a") }
  let(:tenant_b) { create(:tenant, slug: "store-b") }
  let!(:product_a) { create(:product, tenant: tenant_a) }
  let!(:product_b) { create(:product, tenant: tenant_b) }
  let!(:post_a) { create(:social_post, tenant: tenant_a, product: product_a, instagram_media_id: "media-a") }
  let!(:post_b) { create(:social_post, tenant: tenant_b, product: product_b, instagram_media_id: "media-b") }

  it "fails closed without a tenant context" do
    expect(SocialPost.count).to eq(0)
  end

  it "only exposes social posts of the current tenant" do
    within_tenant(tenant_a) do
      expect(SocialPost.pluck(:id)).to eq([ post_a.id ])
      expect(SocialPost.find_by(id: post_b.id)).to be_nil
    end

    within_tenant(tenant_b) do
      expect(SocialPost.pluck(:id)).to eq([ post_b.id ])
      expect(SocialPost.find_by(id: post_a.id)).to be_nil
    end
  end

  it "rejects inserting a post for another tenant" do
    expect do
      within_tenant(tenant_a) do
        post = SocialPost.new(tenant: tenant_b, product: product_b)
        post.save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "rejects moving a post to another tenant" do
    expect do
      within_tenant(tenant_a) { post_a.update_column(:tenant_id, tenant_b.id) }
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "does not allow deleting rows of another tenant" do
    deleted = within_tenant(tenant_a) { SocialPost.where(id: post_b.id).delete_all }

    expect(deleted).to eq(0)
    expect(within_tenant(tenant_b) { SocialPost.exists?(post_b.id) }).to be(true)
  end
end
