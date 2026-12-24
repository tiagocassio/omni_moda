# frozen_string_literal: true

require "rails_helper"

RSpec.describe ConversationPolicy do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:conversation) { create(:conversation, tenant: tenant, branch: branch) }
  let(:user) { create(:user) }

  def policy_for(actor, record = conversation)
    described_class.new(actor, record)
  end

  %w[owner staff].each do |role|
    context "when the user is #{role}" do
      before do
        create_membership(tenant: tenant, user: user, role: role,
                          branches: role == "staff" ? [ branch ] : nil)
      end

      it "can read, reply and manage conversations in the assigned branch" do
        within_tenant(tenant) do
          policy = policy_for(user)
          expect(policy.index?).to be(true)
          expect(policy.show?).to be(true)
          expect(policy.reply?).to be(true)
          expect(policy.manage?).to be(true)
        end
      end
    end
  end

  context "when the user is a sales attendant" do
    before { create_membership(tenant: tenant, user: user, role: "sales_attendant", branches: [ branch ]) }

    it "can read and reply but cannot manage" do
      within_tenant(tenant) do
        policy = policy_for(user)
        expect(policy.index?).to be(true)
        expect(policy.show?).to be(true)
        expect(policy.reply?).to be(true)
        expect(policy.manage?).to be(false)
      end
    end
  end

  context "when the user is a stock operator" do
    before { create_membership(tenant: tenant, user: user, role: "stock_operator", branches: [ branch ]) }

    it "cannot access the inbox" do
      within_tenant(tenant) do
        expect(policy_for(user).index?).to be(false)
        expect(policy_for(user).show?).to be(false)
        expect(policy_for(user).reply?).to be(false)
      end
    end
  end

  context "when the user is a branch-scoped manager of another branch" do
    before do
      other_branch = create(:branch, tenant: tenant, name: "Outra Filial", slug: "outra-filial")
      create_membership(tenant: tenant, user: user, role: "staff", branches: [ other_branch ])
    end

    it "cannot access conversations from unassigned branches" do
      within_tenant(tenant) do
        expect(policy_for(user).index?).to be(true)
        expect(policy_for(user).show?).to be(false)
        expect(policy_for(user).reply?).to be(false)
      end
    end
  end

  context "when the user belongs to another tenant" do
    before { create_membership(tenant: create(:tenant), user: user, role: "owner") }

    it "forbids access" do
      within_tenant(tenant) do
        expect(policy_for(user).index?).to be(false)
        expect(policy_for(user).show?).to be(false)
        expect(policy_for(user).reply?).to be(false)
      end
    end
  end

  context "when the user is a platform super admin" do
    let(:user) { create(:user, :admin) }

    it "allows everything without a membership" do
      within_tenant(tenant) do
        expect(policy_for(user).index?).to be(true)
        expect(policy_for(user).show?).to be(true)
        expect(policy_for(user).reply?).to be(true)
        expect(policy_for(user).manage?).to be(true)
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
