require "rails_helper"

RSpec.describe "Tenant isolation through Row-Level Security" do
  let(:tenant_a) { create(:tenant, slug: "store-a") }
  let(:tenant_b) { create(:tenant, slug: "store-b") }
  let(:user_a) { create(:user) }
  let(:user_b) { create(:user) }
  let!(:membership_a) { create_membership(tenant: tenant_a, user: user_a, role: "owner") }
  let!(:membership_b) { create_membership(tenant: tenant_b, user: user_b, role: "staff") }

  it "runs as a database role without superuser or bypass RLS privileges" do
    role = ActiveRecord::Base.connection.select_one(
      "SELECT rolsuper, rolbypassrls FROM pg_roles WHERE rolname = current_user"
    )

    expect(role["rolsuper"]).to be(false)
    expect(role["rolbypassrls"]).to be(false)
  end

  it "fails closed when no tenant context is set" do
    expect(Membership.count).to eq(0)
  end

  it "only exposes rows of the current tenant" do
    within_tenant(tenant_a) do
      expect(Membership.pluck(:id)).to eq([ membership_a.id ])
    end

    within_tenant(tenant_b) do
      expect(Membership.pluck(:id)).to eq([ membership_b.id ])
    end
  end

  it "rejects inserting a row for another tenant" do
    expect do
      within_tenant(tenant_a) do
        membership = Membership.new(tenant: tenant_b, user: user_b, role: system_role("branch_manager"))
        membership.save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "rejects moving a row to another tenant" do
    expect do
      within_tenant(tenant_a) do
        membership_a.update!(tenant: tenant_b)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "does not allow deleting rows of another tenant" do
    deleted = within_tenant(tenant_a) do
      Membership.where(id: membership_b.id).delete_all
    end

    expect(deleted).to eq(0)
    expect(within_tenant(tenant_b) { Membership.exists?(membership_b.id) }).to be(true)
  end

  it "restores the previous setting when the block raises" do
    expect do
      within_tenant(tenant_a) { raise "boom" }
    end.to raise_error("boom")

    expect(OmniModa::TenantContext.current_tenant_id).to be_nil
    expect(Membership.count).to eq(0)
  end
end
