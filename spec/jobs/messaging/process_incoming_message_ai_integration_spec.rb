# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Messaging job AI integration" do
  let(:tenant) do
    create(:tenant, slug: "demo", whatsapp_driver: "wuzapi", name: "Loja Integração",
           whatsapp_phone: "5511999990000")
  end
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let!(:product) { create(:product, tenant: tenant, name: "Vestido Midi") }
  let!(:variant) do
    create(:product_variant, product: product, branch: branch, sku: "VEST-777", price_cents: 14990,
           stock_total: 4, stock_reserved: 1)
  end

  it "wires the inbound job through the AI agent to an outbound message and outbox events" do
    payload = {
      "from" => "5511999990000",
      "body" => "Quero o SKU VEST-777",
      "id" => "wamid-ai-job-1",
      "customer_name" => "Ana"
    }

    Messaging::ProcessIncomingMessageJob.perform_now(
      tenant_id: tenant.id,
      branch_id: branch.id,
      channel: "whatsapp",
      payload: payload,
      driver: "wuzapi"
    )

    within_tenant(tenant, branch: branch) do
      conversation = Conversation.find_by!(external_user_id: "5511999990000")
      inbound = conversation.messages.find_by!(direction: "inbound")
      outbound = conversation.messages.find_by!(direction: "outbound")
      run = AgentRun.find_by!(inbound_message_id: inbound.id)

      expect(conversation.messages.count).to eq(2)
      expect(outbound.content).to include("Vestido Midi", "VEST-777", "R$ 149,90", "3 unidade")
      expect(outbound.status).to eq("sent")
      expect(outbound.ai_authored?).to be(true)
      expect(outbound.metadata["agent_run_id"]).to eq(run.id)
      expect(run.status).to eq("completed")
      expect(run.tool_calls_count).to eq(1)
      expect(run.tool_calls.first.tool_name).to eq("lookup_product_by_sku")

      expect(DomainEvent.where(event_type: "message.received").count).to eq(1)
      expect(DomainEvent.where(event_type: "message.sent").count).to eq(1)
      expect(DomainEvent.where(event_type: "agent.run_completed").count).to eq(1)
      expect(OutboxMessage.where(event_type: "message.sent").count).to eq(1)
      expect(OutboxMessage.where(event_type: "agent.run_completed").count).to eq(1)
      expect(OutboxMessage.where(status: "pending").count).to be >= 3
    end
  end
end
