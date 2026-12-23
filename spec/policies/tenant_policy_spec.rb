require "rails_helper"

RSpec.describe TenantPolicy do
  let(:tenant) { create(:tenant) }
  let(:user) { create(:user) }

  def policy_for(actor)
    described_class.new(actor, tenant)
  end

  context "when the user is a staff member" do
    before { create_membership(tenant: tenant, user: user, role: "staff") }

    it "allows viewing the store but not changing it" do
      within_tenant(tenant) do
        policy = policy_for(user)

        expect(policy.show?).to be(true)
        expect(policy.update?).to be(false)
        expect(policy.destroy?).to be(false)
      end
    end
  end

  context "when the user is an owner" do
    before { create_membership(tenant: tenant, user: user, role: "owner") }

    it "allows viewing and changing the store" do
      within_tenant(tenant) do
        policy = policy_for(user)

        expect(policy.show?).to be(true)
        expect(policy.update?).to be(true)
        expect(policy.destroy?).to be(true)
      end
    end
  end

  context "when the user belongs to another store" do
    let(:other_tenant) { create(:tenant) }

    before { create_membership(tenant: other_tenant, user: user, role: "owner") }

    it "forbids access" do
      within_tenant(tenant) do
        expect(policy_for(user).show?).to be(false)
        expect(policy_for(user).update?).to be(false)
      end
    end
  end

  context "when the user is a platform super admin" do
    let(:user) { create(:user, :admin) }

    it "allows everything without a membership" do
      within_tenant(tenant) do
        expect(policy_for(user).show?).to be(true)
        expect(policy_for(user).update?).to be(true)
        expect(policy_for(user).destroy?).to be(true)
      end
    end
  end

  it "forbids guests" do
    within_tenant(tenant) do
      expect(policy_for(nil).show?).to be(false)
      expect(policy_for(nil).update?).to be(false)
    end
  end
end
