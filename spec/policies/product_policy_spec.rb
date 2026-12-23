require "rails_helper"

RSpec.describe ProductPolicy do
  let(:tenant) { create(:tenant) }
  let(:product) { create(:product, tenant: tenant) }
  let(:user) { create(:user) }

  def policy_for(actor, record = product)
    described_class.new(actor, record)
  end

  %w[owner staff].each do |role|
    context "when the user is #{role}" do
      before { create_membership(tenant: tenant, user: user, role: role) }

      it "manages products in the tenant" do
        within_tenant(tenant) do
          policy = policy_for(user)

          expect(policy.index?).to be(true)
          expect(policy.create?).to be(true)
          expect(policy.show?).to be(true)
          expect(policy.update?).to be(true)
          expect(policy.destroy?).to be(true)
        end
      end

      it "forbids products from another tenant" do
        other_product = create(:product, tenant: create(:tenant))

        within_tenant(tenant) do
          expect(policy_for(user, other_product).show?).to be(false)
          expect(policy_for(user, other_product).update?).to be(false)
        end
      end
    end
  end

  context "when the user belongs to another tenant" do
    before { create_membership(tenant: create(:tenant), user: user, role: "owner") }

    it "forbids access" do
      within_tenant(tenant) do
        expect(policy_for(user).index?).to be(false)
        expect(policy_for(user).show?).to be(false)
        expect(policy_for(user).update?).to be(false)
      end
    end
  end

  context "when the user is a platform super admin" do
    let(:user) { create(:user, :admin) }

    it "allows everything without a membership" do
      within_tenant(tenant) do
        expect(policy_for(user).index?).to be(true)
        expect(policy_for(user).show?).to be(true)
        expect(policy_for(user).update?).to be(true)
        expect(policy_for(user).destroy?).to be(true)
      end
    end
  end

  it "forbids guests" do
    within_tenant(tenant) do
      expect(policy_for(nil).index?).to be(false)
      expect(policy_for(nil).show?).to be(false)
    end
  end
end
