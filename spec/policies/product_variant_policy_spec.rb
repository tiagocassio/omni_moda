require "rails_helper"

RSpec.describe ProductVariantPolicy do
  let(:tenant) { create(:tenant) }
  let(:product) { create(:product, tenant: tenant) }
  let(:variant) { create(:product_variant, product: product) }
  let(:user) { create(:user) }

  def policy_for(actor)
    described_class.new(actor, variant)
  end

  %w[owner staff].each do |role|
    it "allows #{role} to adjust stock in the tenant" do
      create_membership(tenant: tenant, user: user, role: role)

      within_tenant(tenant) do
        expect(policy_for(user).adjust_stock?).to be(true)
        expect(policy_for(user).update?).to be(true)
      end
    end
  end

  it "forbids users from another tenant" do
    create_membership(tenant: create(:tenant), user: user, role: "owner")

    within_tenant(tenant) do
      expect(policy_for(user).adjust_stock?).to be(false)
    end
  end

  it "allows a platform super admin" do
    admin = create(:user, :admin)

    within_tenant(tenant) do
      expect(policy_for(admin).adjust_stock?).to be(true)
    end
  end

  it "forbids guests" do
    within_tenant(tenant) do
      expect(policy_for(nil).adjust_stock?).to be(false)
    end
  end
end
