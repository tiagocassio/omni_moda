# frozen_string_literal: true

require "rails_helper"

RSpec.describe Branches::Commands::CreateBranch do
  let(:tenant) { create(:tenant) }

  it "creates a branch and records a branch-created domain event" do
    result = within_tenant(tenant) do
      CommandBus.dispatch(
        described_class,
        tenant: tenant,
        attributes: { name: "Filial Oeste", slug: "filial-oeste", code: "oeste", active: true }
      )
    end

    expect(result.success).to be(true)
    expect(result.branch).to be_persisted

    within_tenant(tenant) do
      event = DomainEvent.find_by!(event_type: OmniModa::KafkaTopics::BRANCH_CREATED)
      expect(event.aggregate_type).to eq("Branch")
      expect(event.aggregate_id).to eq(result.branch.id)
      expect(event.payload).to include("slug" => "filial-oeste")
      expect(event.metadata["branch_id"]).to eq(result.branch.id)
      expect(OutboxMessage.find_by!(domain_event_id: event.id).topic).to eq("branch-created")
    end
  end

  it "returns validation errors without recording an event" do
    result = within_tenant(tenant) do
      CommandBus.dispatch(described_class, tenant: tenant, attributes: { name: "", slug: "" })
    end

    expect(result.success).to be(false)
    expect(result.branch).not_to be_persisted
    expect(DomainEvent.where(event_type: OmniModa::KafkaTopics::BRANCH_CREATED)).to be_empty
  end
end
