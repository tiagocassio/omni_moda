# frozen_string_literal: true

require "rails_helper"

RSpec.describe AgentRunPolicy, type: :policy do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:conversation) { create(:conversation, tenant: tenant, branch: branch) }
  let(:run) { create(:agent_run, tenant: tenant, branch: branch, conversation: conversation) }
  let(:user) { create(:user) }

  before do
    RbacSeeder.seed_system!
  end

  def policy_for(actor, record = run)
    described_class.new(actor, record)
  end

  context "when the user is a branch manager" do
    before { create_membership(tenant: tenant, user: user, role: "branch_manager", branches: [ branch ]) }

    it "can read and manage runs in the assigned branch" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.show?).to be(true)
        expect(policy.manage?).to be(true)
        expect(policy.update?).to be(true)
      end
    end
  end

  context "when the user is a sales attendant" do
    before { create_membership(tenant: tenant, user: user, role: "sales_attendant", branches: [ branch ]) }

    it "cannot read or manage runs" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.show?).to be(false)
        expect(policy.manage?).to be(false)
      end
    end
  end

  context "when the user is scoped to another branch" do
    before do
      other_branch = create(:branch, tenant: tenant, name: "Outra Filial", slug: "outra-filial-agent-policy")
      create_membership(tenant: tenant, user: user, role: "branch_manager", branches: [ other_branch ])
    end

    it "cannot access runs in unassigned branches" do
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
