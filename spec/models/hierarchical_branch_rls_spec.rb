# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Hierarchical tenant and branch RLS" do
  let(:tenant_a) { create(:tenant, slug: "hierarchy-a") }
  let(:tenant_b) { create(:tenant, slug: "hierarchy-b") }
  let!(:hq_a) { within_tenant(tenant_a) { tenant_a.headquarters_branch } }
  let!(:second_branch_a) { create(:branch, tenant: tenant_a, name: "Filial Sul", slug: "filial-sul") }
  let!(:hq_b) { within_tenant(tenant_b) { tenant_b.headquarters_branch } }
  let!(:product_a) { create(:product, tenant: tenant_a, name: "Vestido Hierárquico") }
  let!(:product_b) { create(:product, tenant: tenant_b, name: "Vestido Outra Loja") }
  let!(:variant_hq_a) { create(:product_variant, product: product_a, branch: hq_a, sku: "HIER-HQ") }
  let!(:variant_south_a) { create(:product_variant, product: product_a, branch: second_branch_a, sku: "HIER-SUL") }
  let!(:variant_hq_b) { create(:product_variant, product: product_b, branch: hq_b, sku: "HIER-B") }
  let!(:post_hq_a) { create(:social_post, tenant: tenant_a, product: product_a, branch: hq_a) }
  let!(:post_south_a) { create(:social_post, tenant: tenant_a, product: product_a, branch: second_branch_a) }
  let!(:post_hq_b) { create(:social_post, tenant: tenant_b, product: product_b, branch: hq_b) }

  it "fails closed without a tenant context and enforces tenant isolation" do
    expect(Branch.count).to eq(0)
    expect(ProductVariant.count).to eq(0)
    expect(SocialPost.count).to eq(0)

    within_tenant(tenant_a) do
      expect(Branch.pluck(:id)).to contain_exactly(hq_a.id, second_branch_a.id)
      expect(ProductVariant.pluck(:id)).to contain_exactly(variant_hq_a.id, variant_south_a.id)
      expect(ProductVariant.find_by(id: variant_hq_b.id)).to be_nil
      expect(SocialPost.pluck(:id)).to contain_exactly(post_hq_a.id, post_south_a.id)
      expect(SocialPost.find_by(id: post_hq_b.id)).to be_nil
    end
  end

  it "restricts branch-scoped reads to the allowed branch ids" do
    OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
      expect(OmniModa::TenantContext.current_scope).to eq("branch")
      expect(OmniModa::TenantContext.current_branch_ids).to eq([ hq_a.id ])
      expect(Branch.pluck(:id)).to eq([ hq_a.id ])
      expect(ProductVariant.pluck(:id)).to eq([ variant_hq_a.id ])
      expect(SocialPost.pluck(:id)).to eq([ post_hq_a.id ])
    end

    OmniModa::TenantContext.with(tenant_a, branches: [ hq_a, second_branch_a ], scope: "branch") do
      expect(ProductVariant.pluck(:id)).to contain_exactly(variant_hq_a.id, variant_south_a.id)
      expect(SocialPost.pluck(:id)).to contain_exactly(post_hq_a.id, post_south_a.id)
    end
  end

  it "fails closed for a branch scope with no allowed branches" do
    OmniModa::TenantContext.with(tenant_a, branches: [], scope: "branch") do
      expect(Branch.count).to eq(0)
      expect(ProductVariant.count).to eq(0)
      expect(SocialPost.count).to eq(0)
    end
  end

  it "rejects inserting branch-scoped rows outside the allowed branches" do
    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        variant = ProductVariant.new(product: product_a, branch: second_branch_a, sku: "HIER-FORBIDDEN", price_cents: 100)
        variant.save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)

    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        post = SocialPost.new(tenant: tenant_a, product: product_a, branch: second_branch_a)
        post.save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "restricts membership branch assignments to the active branch scope" do
    membership = create_membership(tenant: tenant_a, user: create(:user), role: "branch_manager", branches: [ hq_a ])
    second_membership = create_membership(
      tenant: tenant_a, user: create(:user), role: "branch_manager", branches: [ second_branch_a ]
    )

    OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
      expect(MembershipBranch.pluck(:membership_id)).to eq([ membership.id ])
    end
    OmniModa::TenantContext.with(tenant_a, branch: second_branch_a) do
      expect(MembershipBranch.pluck(:membership_id)).to eq([ second_membership.id ])
    end
  end
end
