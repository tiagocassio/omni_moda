# frozen_string_literal: true

require "rails_helper"

RSpec.describe MembershipBranch, type: :model do
  let(:tenant) { create(:tenant) }
  let(:user) { create(:user) }
  let(:membership) { create_membership(tenant: tenant, user: user, role: "branch_manager") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }

  it "prevents duplicate branch assignments for a membership" do
    within_tenant(tenant) do
      described_class.find_or_create_by!(tenant: tenant, membership: membership, branch: branch)
      duplicate = described_class.new(tenant: tenant, membership: membership, branch: branch)

      expect(duplicate).not_to be_valid
    end
  end

  it "rejects branches from another tenant" do
    other_tenant = create(:tenant)
    other_branch = within_tenant(other_tenant) { other_tenant.headquarters_branch }

    within_tenant(tenant) do
      assignment = described_class.new(tenant: tenant, membership: membership, branch: other_branch)

      expect(assignment).not_to be_valid
    end
  end
end
