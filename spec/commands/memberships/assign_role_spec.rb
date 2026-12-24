# frozen_string_literal: true

require "rails_helper"

RSpec.describe Memberships::Commands::AssignRole do
  let(:tenant) { create(:tenant) }
  let(:user) { create(:user) }
  let(:membership) { create_membership(tenant: tenant, user: user, role: "branch_manager") }
  let(:sales_role) { system_role("sales_attendant") }
  let(:owner_role) { system_role("tenant_owner") }
  let(:second_branch) { create(:branch, tenant: tenant, name: "Filial Norte", slug: "filial-norte") }

  it "assigns a branch-scoped role and branch assignments, emitting a domain event" do
    result = within_tenant(tenant) do
      CommandBus.dispatch(
        described_class,
        membership: membership,
        role: sales_role,
        branch_ids: [ second_branch.id ]
      )
    end

    expect(result.success).to be(true)
    within_tenant(tenant) do
      membership.reload
      expect(membership.role).to eq(sales_role)
      expect(membership.assigned_branch_ids).to eq([ second_branch.id ])
    end

    within_tenant(tenant) do
      event = DomainEvent.find_by!(event_type: OmniModa::KafkaTopics::MEMBERSHIP_ROLE_ASSIGNED)
      expect(event.aggregate_type).to eq("Membership")
      expect(event.aggregate_id).to eq(membership.id)
      expect(event.payload).to include("role_key" => "sales_attendant")
    end
  end

  it "requires at least one branch for branch-scoped roles" do
    result = within_tenant(tenant) do
      CommandBus.dispatch(described_class, membership: membership, role: sales_role, branch_ids: [])
    end

    expect(result.success).to be(false)
  end

  it "rejects branches from another tenant" do
    other_branch = create(:branch, tenant: create(:tenant))

    result = within_tenant(tenant) do
      CommandBus.dispatch(described_class, membership: membership, role: sales_role, branch_ids: [ other_branch.id ])
    end

    expect(result.success).to be(false)
  end

  it "assigns tenant-wide roles keeping branch assignments optional" do
    result = within_tenant(tenant) do
      CommandBus.dispatch(described_class, membership: membership, role: owner_role, branch_ids: [])
    end

    expect(result.success).to be(true)
    within_tenant(tenant) do
      expect(membership.reload.role).to eq(owner_role)
    end
  end
end
