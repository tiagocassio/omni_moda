# frozen_string_literal: true

require "rails_helper"

RSpec.describe BranchPolicy do
  let(:tenant) { create(:tenant) }
  let(:headquarters) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:user) { create(:user) }

  def policy_for(actor, record = headquarters)
    described_class.new(actor, record)
  end

  it "allows an owner to manage all branches of the tenant" do
    create_membership(tenant: tenant, user: user, role: "owner")
    other_branch = create(:branch, tenant: tenant)

    within_tenant(tenant) do
      policy = policy_for(user, other_branch)

      expect(policy.index?).to be(true)
      expect(policy.show?).to be(true)
      expect(policy.create?).to be(true)
      expect(policy.update?).to be(true)
      expect(policy.destroy?).to be(true)
    end
  end

  it "allows a branch manager to manage only assigned branches" do
    create_membership(tenant: tenant, user: user, role: "branch_manager", branches: [ headquarters ])
    other_branch = create(:branch, tenant: tenant)

    within_tenant(tenant) do
      expect(policy_for(user, headquarters).update?).to be(true)
      expect(policy_for(user, other_branch).update?).to be(false)
      expect(policy_for(user, headquarters).destroy?).to be(false)
    end
  end

  it "allows a stock operator to read assigned branches" do
    create_membership(tenant: tenant, user: user, role: "stock_operator", branches: [ headquarters ])

    within_tenant(tenant) do
      expect(policy_for(user).index?).to be(true)
      expect(policy_for(user).show?).to be(true)
      expect(policy_for(user).create?).to be(false)
      expect(policy_for(user).update?).to be(false)
    end
  end

  it "forbids users from another tenant and guests" do
    outsider = create(:user)
    create_membership(tenant: create(:tenant), user: outsider, role: "owner")

    within_tenant(tenant) do
      expect(policy_for(outsider).show?).to be(false)
      expect(policy_for(nil).show?).to be(false)
    end
  end

  it "allows a platform super admin without a membership" do
    admin = create(:user, :admin)

    within_tenant(tenant) do
      expect(policy_for(admin).update?).to be(true)
    end
  end
end
