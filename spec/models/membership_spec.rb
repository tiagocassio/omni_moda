# frozen_string_literal: true

require "rails_helper"

RSpec.describe Membership, type: :model do
  let(:tenant) { create(:tenant) }
  let(:user) { create(:user) }
  let(:owner_role) { system_role("tenant_owner") }
  let(:manager_role) { system_role("branch_manager") }

  it "requires a role" do
    membership = within_tenant(tenant) { Membership.new(tenant: tenant, user: user) }

    expect(membership).not_to be_valid
    expect(membership.errors[:role]).to be_present
  end

  it "accepts a tenant system role" do
    membership = within_tenant(tenant) { Membership.create!(tenant: tenant, user: user, role: owner_role) }

    expect(membership).to be_persisted
    expect(membership).to be_tenant_scope
  end

  it "rejects a role from another tenant" do
    other_tenant = create(:tenant)
    custom_role = within_tenant(other_tenant) do
      Role.create!(tenant: other_tenant, name: "Custom", key: "custom", scope_type: "tenant")
    end
    membership = within_tenant(tenant) { Membership.new(tenant: tenant, user: user, role: custom_role) }

    expect(membership).not_to be_valid
  end

  it "does not allow two memberships for the same user in a tenant" do
    within_tenant(tenant) do
      Membership.create!(tenant: tenant, user: user, role: owner_role)
      duplicate = Membership.new(tenant: tenant, user: user, role: manager_role)

      expect(duplicate).not_to be_valid
    end
  end

  it "fills tenant_id from Current.tenant" do
    membership = within_tenant(tenant) { Membership.create!(user: user, role: manager_role) }

    expect(membership.tenant_id).to eq(tenant.id)
  end

  it "delegates permission grants to its role" do
    membership = within_tenant(tenant) { Membership.create!(tenant: tenant, user: user, role: owner_role) }

    expect(membership.allows?(:products, :create)).to be(true)
    expect(membership.allows?(:mystery, :read)).to be(false)
  end
end
