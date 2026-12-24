# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ai::Commands::RunAgentForMessage do
  let(:tenant) do
    create(:tenant, slug: "agent-store", name: "Loja IA", whatsapp_phone: "5511999990000",
           instagram_handle: "loja_ia")
  end
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let!(:product) { create(:product, tenant: tenant, name: "Vestido Midi", category: "Vestidos") }
  let!(:variant) do
    create(:product_variant, product: product, branch: branch, sku: "VEST-001", color: "Preto", size: "M",
           price_cents: 12990, stock_total: 5, stock_reserved: 2)
  end
  let(:conversation) do
    create(:conversation, tenant: tenant, branch: branch, status: "open", external_user_id: "5511999990000",
           customer_name: "Ana")
  end
  let(:message) do
    create(:message, tenant: tenant, conversation: conversation, branch: branch,
           content: "Quero o SKU VEST-001", metadata: { "sku" => "VEST-001" })
  end

  def run_agent(force: false)
    within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, conversation: conversation, message: message, force: force)
    end
  end

  it "runs the hybrid tool loop, persists the audit trail and sends a grounded reply" do
    result = run_agent

    expect(result.success).to be(true)
    expect(result.handled).to be(true)
    expect(result.agent_run).to be_persisted
    expect(result.agent_run.status).to eq("completed")
    expect(result.agent_run.model_name).to eq("stub")
    expect(result.agent_run.prompt_tokens).to be >= 0
    expect(result.agent_run.completion_tokens).to be >= 0
    expect(result.agent_run.tool_calls_count).to eq(1)
    expect(result.agent_run.latency_milliseconds).to be >= 0
    expect(result.agent_run.response_text).to include("Vestido Midi", "R$ 129,90", "3 unidade")
    expect(result.response_text).to include("Vestido Midi", "VEST-001", "R$ 129,90", "3 unidade")

    expect(result.message.direction).to eq("outbound")
    expect(result.message.status).to eq("sent")
    expect(result.message.content).to eq(result.response_text)
    expect(result.message.ai_authored?).to be(true)
    expect(result.message.metadata).to include(
      "authored_by" => "ai", "source" => "ai", "agent_run_id" => result.agent_run.id
    )

    within_tenant(tenant, branch: branch) do
      tool_call = AgentToolCall.find_by!(agent_run_id: result.agent_run.id)
      expect(tool_call.tool_name).to eq("lookup_product_by_sku")
      expect(tool_call.status).to eq("ok")
      expect(tool_call.arguments_json).to eq("sku" => "VEST-001")
      expect(tool_call.result_json).to include(
        "sku" => "VEST-001", "available_stock" => 3, "price_brl" => "R$ 129,90"
      )
      expect(tool_call.duration_milliseconds).to be >= 0

      expect(DomainEvent.where(event_type: "agent.run_completed").count).to eq(1)
      expect(DomainEvent.where(event_type: "message.sent").count).to eq(1)
      expect(OutboxMessage.where(event_type: "message.sent").count).to eq(1)
      agent_outbox = OutboxMessage.find_by!(event_type: "agent.run_completed")
      expect(agent_outbox.topic).to eq("agent-run-completed")
      expect(agent_outbox.payload).to include("event_type" => "agent.run_completed", "branch_id" => branch.id)
      expect(agent_outbox.payload["payload"]).to include(
        "agent_run_id" => result.agent_run.id, "branch_id" => branch.id, "status" => "completed"
      )
      expect(conversation.reload.last_message_preview).to include("Vestido Midi")
    end
  end

  it "does not auto-reply when the tenant disabled the AI agent" do
    within_tenant(tenant) { tenant.update!(ai_agent_enabled: false) }

    result = run_agent

    expect(result.success).to be(true)
    expect(result.handled).to be(false)
    expect(result.agent_run).to be_nil
    within_tenant(tenant, branch: branch) do
      expect(AgentRun.count).to eq(0)
      expect(Message.where(direction: "outbound").count).to eq(0)
    end
  end

  it "does not auto-reply when the conversation is already in human handoff" do
    within_tenant(tenant, branch: branch) { conversation.update!(status: "handoff") }

    result = run_agent

    expect(result.handled).to be(false)
    expect(result.agent_run).to be_nil
    within_tenant(tenant, branch: branch) do
      expect(AgentRun.count).to eq(0)
      expect(Message.where(direction: "outbound").count).to eq(0)
    end
  end

  it "hands off through the deterministic tool and records both events" do
    within_tenant(tenant, branch: branch) { message.update!(content: "Quero falar com um atendente humano") }

    result = run_agent

    expect(result.success).to be(true)
    expect(result.handoff).to be(true)
    expect(result.agent_run.status).to eq("handoff")
    expect(result.response_text).to eq(I18n.t("ai.responses.handoff"))

    within_tenant(tenant, branch: branch) do
      expect(conversation.reload.status).to eq("handoff")
      tool_call = AgentToolCall.find_by!(agent_run_id: result.agent_run.id)
      expect(tool_call.tool_name).to eq("request_human_handoff")
      expect(tool_call.result_json).to include("success" => true, "status" => "handoff")
      expect(DomainEvent.where(event_type: "conversation.handoff_requested").count).to eq(1)
      expect(DomainEvent.where(event_type: "agent.handoff_triggered").count).to eq(1)
      expect(OutboxMessage.find_by!(event_type: "agent.handoff_triggered").topic).to eq("agent-handoff-triggered")
    end
  end

  it "fails the run and emits agent.run_failed when the maximum turns are exceeded" do
    tool_call = {
      "id" => "call-1", "name" => "search_catalog", "arguments" => { "query" => "vestido" }
    }
    allow(Ai::ChatClient).to receive(:call).and_return(
      Ai::ChatClient::Response.new(content: nil, tool_calls: [ tool_call ], prompt_tokens: 5,
                                   completion_tokens: 3, model: "stub")
    )
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("AI_MAX_TURNS", described_class::DEFAULT_MAX_TURNS).and_return("2")

    result = run_agent

    expect(result.success).to be(false)
    expect(result.handled).to be(false)
    expect(result.agent_run.status).to eq("failed")
    expect(result.agent_run.error_message).to include("maximum turns")
    expect(result.agent_run.tool_calls_count).to eq(2)
    within_tenant(tenant, branch: branch) do
      expect(Message.where(direction: "outbound").count).to eq(0)
      expect(DomainEvent.where(event_type: "agent.run_failed").count).to eq(1)
      expect(OutboxMessage.find_by!(event_type: "agent.run_failed").topic).to eq("agent-run-failed")
    end
  end

  it "handles client errors as failed runs without leaking credentials" do
    allow(Ai::ChatClient).to receive(:call).and_raise(Ai::ChatClient::TimeoutError, "timed out")

    result = run_agent

    expect(result.success).to be(false)
    expect(result.agent_run.status).to eq("failed")
    expect(result.agent_run.error_message).to eq("timed out")
    within_tenant(tenant, branch: branch) do
      expect(DomainEvent.where(event_type: "agent.run_failed").count).to eq(1)
    end
  end

  it "respects low confidence handoff configuration" do
    allow(Ai::ChatClient).to receive(:call).and_return(
      Ai::ChatClient::Response.new(content: "Não tenho certeza", tool_calls: [], prompt_tokens: 4,
                                   completion_tokens: 4, model: "stub", confidence: 0.1)
    )

    result = run_agent

    expect(result.handoff).to be(true)
    expect(result.agent_run.status).to eq("handoff")
    within_tenant(tenant, branch: branch) do
      expect(conversation.reload.status).to eq("handoff")
      expect(AgentToolCall.find_by!(agent_run_id: result.agent_run.id).tool_name).to eq("request_human_handoff")
    end
  end

  it "replaces an invented commercial claim with a reply grounded in tool outputs" do
    lookup_call = { "id" => "call-1", "name" => "lookup_product_by_sku", "arguments" => { "sku" => "VEST-001" } }
    responses = [
      Ai::ChatClient::Response.new(content: nil, tool_calls: [ lookup_call ], prompt_tokens: 5,
                                   completion_tokens: 2, model: "stub", confidence: 0.9),
      Ai::ChatClient::Response.new(content: "Tem 999 unidades e custa R$ 1,00!", tool_calls: [],
                                   prompt_tokens: 5, completion_tokens: 5, model: "stub", confidence: 0.9)
    ]
    allow(Ai::ChatClient).to receive(:call).and_return(*responses)

    result = run_agent

    expect(result.success).to be(true)
    expect(result.response_text).not_to include("999")
    expect(result.response_text).not_to include("R$ 1,00")
    expect(result.response_text).to include("Vestido Midi", "R$ 129,90", "3 unidade")
  end
end
