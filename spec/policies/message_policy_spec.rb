# frozen_string_literal: true

require "rails_helper"

RSpec.describe MessagePolicy, type: :policy do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:conversation) { create(:conversation, tenant: tenant, branch: branch) }
  let(:message) { create(:message, tenant: tenant, conversation: conversation, branch: branch) }
  let(:user) { create(:user) }

  before do
    RbacSeeder.seed_system!
  end

  def policy_for(actor, record = message)
    described_class.new(actor, record)
  end

  context "when the user is a branch manager" do
    before { create_membership(tenant: tenant, user: user, role: "branch_manager", branches: [ branch ]) }

    it "can read, reply and manage messages in the assigned branch" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.show?).to be(true)
        expect(policy.create?).to be(true)
        expect(policy.reply?).to be(true)
        expect(policy.manage?).to be(true)
      end
    end
  end

  context "when the user is a sales attendant" do
    before { create_membership(tenant: tenant, user: user, role: "sales_attendant", branches: [ branch ]) }

    it "can read and reply but cannot manage" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.show?).to be(true)
        expect(policy.reply?).to be(true)
        expect(policy.manage?).to be(false)
        expect(policy.destroy?).to be(false)
      end
    end
  end

  context "when the user is a stock operator" do
    before { create_membership(tenant: tenant, user: user, role: "stock_operator", branches: [ branch ]) }

    it "cannot access or reply to messages" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.show?).to be(false)
        expect(policy.create?).to be(false)
        expect(policy.reply?).to be(false)
      end
    end
  end

  context "when the user is scoped to another branch" do
    before do
      other_branch = create(:branch, tenant: tenant, name: "Outra Filial", slug: "outra-filial-policy")
      create_membership(tenant: tenant, user: user, role: "staff", branches: [ other_branch ])
    end

    it "cannot access messages in unassigned branches" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.show?).to be(false)
        expect(policy.reply?).to be(false)
      end
    end
  end

  context "when the user belongs to another tenant" do
    before { create_membership(tenant: create(:tenant), user: user, role: "owner") }

    it "forbids access" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.show?).to be(false)
        expect(policy.reply?).to be(false)
      end
    end
  end

  context "when the user is a platform super admin" do
    let(:user) { create(:user, :admin) }

    it "allows access without a membership" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.show?).to be(true)
        expect(policy.reply?).to be(true)
        expect(policy.manage?).to be(true)
      end
    end
  end
end
