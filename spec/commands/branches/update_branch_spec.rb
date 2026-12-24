# frozen_string_literal: true

require "rails_helper"

RSpec.describe Branches::Commands::UpdateBranch do
  let(:tenant) { create(:tenant) }
  let(:branch) { create(:branch, tenant: tenant, name: "Filial Antiga", slug: "filial-antiga") }

  it "updates the branch and records a branch-updated domain event" do
    result = within_tenant(tenant) do
      CommandBus.dispatch(described_class, tenant: tenant, branch: branch, attributes: { name: "Filial Nova" })
    end

    expect(result.success).to be(true)
    expect(result.branch.name).to eq("Filial Nova")

    within_tenant(tenant) do
      event = DomainEvent.find_by!(event_type: OmniModa::KafkaTopics::BRANCH_UPDATED)
      expect(event.aggregate_id).to eq(branch.id)
      expect(event.payload).to include("name" => "Filial Nova")
    end
  end
end
