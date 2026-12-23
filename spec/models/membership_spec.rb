require "rails_helper"

RSpec.describe Membership, type: :model do
  let(:tenant) { create(:tenant) }
  let(:user) { create(:user) }

  it "defaults the role to staff" do
    membership = within_tenant(tenant) { Membership.create!(tenant: tenant, user: user) }

    expect(membership).to be_staff
  end

  it "accepts the owner role" do
    membership = within_tenant(tenant) { Membership.create!(tenant: tenant, user: user, role: "owner") }

    expect(membership).to be_owner
  end

  it "rejects an unknown role" do
    membership = build(:membership, tenant: tenant, user: user, role: "manager")

    expect(membership).not_to be_valid
  end

  it "does not allow two memberships for the same user in a tenant" do
    within_tenant(tenant) do
      Membership.create!(tenant: tenant, user: user, role: "owner")
      duplicate = Membership.new(tenant: tenant, user: user, role: "staff")

      expect(duplicate).not_to be_valid
    end
  end

  it "fills tenant_id from Current.tenant" do
    membership = within_tenant(tenant) { Membership.create!(user: user, role: "staff") }

    expect(membership.tenant_id).to eq(tenant.id)
  end
end
