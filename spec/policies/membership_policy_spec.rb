require "rails_helper"

RSpec.describe MembershipPolicy do
  let(:tenant) { create(:tenant) }
  let(:user) { create(:user) }
  let(:membership) { create_membership(tenant: tenant, user: user, role: "owner") }

  def policy_for(actor, record = membership)
    described_class.new(actor, record)
  end

  it "allows an owner to manage memberships" do
    within_tenant(tenant) do
      policy = policy_for(user)

      expect(policy.index?).to be(true)
      expect(policy.create?).to be(true)
      expect(policy.update?).to be(true)
      expect(policy.destroy?).to be(true)
    end
  end

  it "forbids a branch manager from managing memberships" do
    staff = create(:user)
    staff_membership = create_membership(tenant: tenant, user: staff, role: "staff")

    within_tenant(tenant) do
      policy = policy_for(staff, staff_membership)

      expect(policy.index?).to be(true)
      expect(policy.create?).to be(false)
      expect(policy.update?).to be(false)
      expect(policy.destroy?).to be(false)
    end
  end

  it "forbids users from other stores" do
    outsider = create(:user)
    create_membership(tenant: create(:tenant), user: outsider, role: "owner")

    within_tenant(tenant) do
      expect(policy_for(outsider).update?).to be(false)
    end
  end

  it "allows a platform super admin" do
    admin = create(:user, :admin)

    within_tenant(tenant) do
      expect(policy_for(admin).update?).to be(true)
    end
  end

  it "forbids guests" do
    within_tenant(tenant) do
      expect(policy_for(nil).update?).to be(false)
    end
  end
end
