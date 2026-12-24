require "rails_helper"

RSpec.describe SocialPostPolicy do
  let(:tenant) { create(:tenant) }
  let(:product) { create(:product, tenant: tenant) }
  let(:social_post) { create(:social_post, tenant: tenant, product: product) }
  let(:user) { create(:user) }

  def policy_for(actor, record = social_post)
    described_class.new(actor, record)
  end

  %w[owner staff].each do |role|
    context "when the user is #{role}" do
      before { create_membership(tenant: tenant, user: user, role: role) }

      it "manages social posts in the tenant" do
        within_tenant(tenant) do
          policy = policy_for(user)

          expect(policy.index?).to be(true)
          expect(policy.show?).to be(true)
          expect(policy.create?).to be(true)
          expect(policy.pin_highlight?).to be(true)
          expect(policy.retry_publish?).to be(true)
          expect(policy_for(user, SocialPost.new(tenant: tenant, product: product)).create?).to be(true)
        end
      end

      it "forbids social posts from another tenant" do
        other_post = create(:social_post, tenant: create(:tenant))

        within_tenant(tenant) do
          expect(policy_for(user, other_post).show?).to be(false)
          expect(policy_for(user, other_post).pin_highlight?).to be(false)
          expect(policy_for(user, other_post).retry_publish?).to be(false)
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
        expect(policy_for(user).create?).to be(false)
        expect(policy_for(user).pin_highlight?).to be(false)
        expect(policy_for(user).retry_publish?).to be(false)
      end
    end
  end

  context "when the user is a platform super admin" do
    let(:user) { create(:user, :admin) }

    it "allows everything without a membership" do
      within_tenant(tenant) do
        policy = policy_for(user)

        expect(policy.index?).to be(true)
        expect(policy.show?).to be(true)
        expect(policy.create?).to be(true)
        expect(policy.pin_highlight?).to be(true)
        expect(policy.retry_publish?).to be(true)
      end
    end
  end

  it "forbids guests" do
    within_tenant(tenant) do
      policy = policy_for(nil)

      expect(policy.index?).to be(false)
      expect(policy.show?).to be(false)
      expect(policy.create?).to be(false)
      expect(policy.pin_highlight?).to be(false)
      expect(policy.retry_publish?).to be(false)
    end
  end
end
