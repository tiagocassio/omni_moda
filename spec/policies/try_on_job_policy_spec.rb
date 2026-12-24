# frozen_string_literal: true

require "rails_helper"

RSpec.describe TryOnJobPolicy, type: :policy do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant) }
  let(:consent) { create(:try_on_consent, tenant: tenant, branch: branch) }
  let(:job) { create(:try_on_job, tenant: tenant, branch: branch, try_on_consent: consent, product: product) }
  let(:user) { create(:user) }

  before { RbacSeeder.seed_system! }

  def policy_for(actor, record = job)
    described_class.new(actor, record)
  end

  context "when the user is a branch manager" do
    before { create_membership(tenant: tenant, user: user, role: "branch_manager", branches: [ branch ]) }

    it "can read and manage jobs in the assigned branch" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.index?).to be(true)
        expect(policy.show?).to be(true)
        expect(policy.manage?).to be(true)
        expect(policy.revoke?).to be(true)
        expect(policy.purge?).to be(true)
      end
    end
  end

  context "when the user is a sales attendant" do
    before { create_membership(tenant: tenant, user: user, role: "sales_attendant", branches: [ branch ]) }

    it "can read but cannot manage or purge jobs" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.show?).to be(true)
        expect(policy.manage?).to be(false)
        expect(policy.revoke?).to be(false)
        expect(policy.purge?).to be(false)
      end
    end
  end

  context "when the user is a stock operator" do
    before { create_membership(tenant: tenant, user: user, role: "stock_operator", branches: [ branch ]) }

    it "cannot read or manage try-on jobs" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.show?).to be(false)
        expect(policy.manage?).to be(false)
      end
    end
  end

  context "when the user is scoped to another branch" do
    before do
      other_branch = create(:branch, tenant: tenant, name: "Outra Filial", slug: "outra-filial-try-on-policy")
      create_membership(tenant: tenant, user: user, role: "branch_manager", branches: [ other_branch ])
    end

    it "cannot access jobs in unassigned branches" do
      within_tenant(tenant) do
        expect(policy_for(user).show?).to be(false)
      end
    end
  end

  context "when the user is a platform super admin" do
    let(:user) { create(:user, :admin) }

    it "allows access without a membership" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.show?).to be(true)
        expect(policy.manage?).to be(true)
      end
    end
  end
end
