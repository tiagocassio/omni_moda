# frozen_string_literal: true

require "rails_helper"

RSpec.describe TryOnConsentPolicy, type: :policy do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:consent) { create(:try_on_consent, tenant: tenant, branch: branch) }
  let(:user) { create(:user) }

  before { RbacSeeder.seed_system! }

  def policy_for(actor, record = consent)
    described_class.new(actor, record)
  end

  context "when the user is a branch manager" do
    before { create_membership(tenant: tenant, user: user, role: "branch_manager", branches: [ branch ]) }

    it "can read and manage consents in the assigned branch" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.show?).to be(true)
        expect(policy.manage?).to be(true)
        expect(policy.revoke?).to be(true)
      end
    end
  end

  context "when the user is a sales attendant" do
    before { create_membership(tenant: tenant, user: user, role: "sales_attendant", branches: [ branch ]) }

    it "can read but cannot revoke consents" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.show?).to be(true)
        expect(policy.revoke?).to be(false)
      end
    end
  end
end
