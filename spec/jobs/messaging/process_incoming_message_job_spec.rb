# frozen_string_literal: true

require "rails_helper"

RSpec.describe Messaging::ProcessIncomingMessageJob, type: :job do
  let(:tenant) { create(:tenant, slug: "demo", whatsapp_driver: "wuzapi") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }

  before do
    within_tenant(tenant) { tenant.update!(ai_agent_enabled: false) }
  end

  it "parses the webhook payload inside the tenant context and persists the inbound message" do
    payload = {
      "from" => "5511999990000",
      "body" => "Oi, quero comprar SKU-123",
      "id" => "wamid-job-1",
      "customer_name" => "Ana"
    }

    described_class.perform_now(
      tenant_id: tenant.id,
      branch_id: branch.id,
      channel: "whatsapp",
      payload: payload,
      driver: "wuzapi"
    )

    within_tenant(tenant, branch: branch) do
      conversation = Conversation.find_by!(channel: "whatsapp", external_user_id: "5511999990000")
      expect(conversation.messages.count).to eq(1)
      expect(conversation.messages.first.content).to eq("Oi, quero comprar SKU-123")
      expect(conversation.messages.first.metadata["raw_event_type"]).to eq("whatsapp_wuzapi")
      expect(conversation.last_message_preview).to eq("Oi, quero comprar SKU-123")
      expect(DomainEvent.where(event_type: "message.received").count).to eq(1)
    end
  end

  it "ignores unknown tenants" do
    expect do
      described_class.perform_now(
        tenant_id: SecureRandom.uuid, branch_id: SecureRandom.uuid, channel: "whatsapp", payload: {}, driver: "wuzapi"
      )
    end.not_to raise_error
  end
end
