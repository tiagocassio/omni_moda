# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ai::Queries::AgentRunAudit do
  let(:tenant) { create(:tenant, slug: "audit-store") }
  let!(:hq) { within_tenant(tenant) { tenant.headquarters_branch } }
  let!(:second_branch) { create(:branch, tenant: tenant, name: "Filial Auditoria", slug: "filial-audit") }
  let!(:conversation_hq) do
    create(:conversation, tenant: tenant, branch: hq, external_user_id: "audit-1", customer_name: "Ana Auditoria")
  end
  let!(:conversation_second) do
    create(:conversation, tenant: tenant, branch: second_branch, external_user_id: "audit-2",
           customer_name: "Beatriz Auditoria")
  end
  let!(:run_completed) do
    create(:agent_run, tenant: tenant, branch: hq, conversation: conversation_hq, status: "completed",
           latency_milliseconds: 450, prompt_tokens: 100, completion_tokens: 40, tool_calls_count: 1)
  end
  let!(:run_failed) do
    create(:agent_run, :failed, tenant: tenant, branch: hq, conversation: conversation_hq, latency_milliseconds: 80,
           error_message: "boom", response_text: nil)
  end
  let!(:run_second) do
    create(:agent_run, tenant: tenant, branch: second_branch, conversation: conversation_second, status: "handoff",
           latency_milliseconds: 200, response_text: "Atendimento humano")
  end
  let!(:other_tenant_run) do
    create(:agent_run, tenant: create(:tenant), status: "completed")
  end
  let!(:tool_call) do
    create(:agent_tool_call, agent_run: run_completed, tenant: tenant, branch: hq, tool_name: "lookup_product_by_sku",
           result_json: { "available_stock" => 3, "sku" => "VEST-001" }, duration_milliseconds: 33)
  end

  def query(params = {})
    QueryBus.ask(
      described_class,
      scope: tenant.agent_runs,
      tenant: tenant,
      params: params
    )
  end

  it "lists runs ordered by most recent with loaded tool calls and status counts" do
    result = within_tenant(tenant) { query }

    expect(result.runs.map(&:id)).to contain_exactly(run_completed.id, run_failed.id, run_second.id)
    expect(result.runs.map(&:id)).not_to include(other_tenant_run.id)
    expect(result.counts).to include("completed" => 1, "failed" => 1, "handoff" => 1)
    loaded = result.runs.find { |run| run.id == run_completed.id }
    expect(loaded.tool_calls.map(&:id)).to eq([ tool_call.id ])
    expect(loaded.tool_calls.first.result_json["available_stock"]).to eq(3)
  end

  it "filters by status and search term" do
    within_tenant(tenant) do
      expect(query(status: "failed").runs.map(&:id)).to eq([ run_failed.id ])
      expect(query(q: "beatriz").runs.map(&:id)).to eq([ run_second.id ])
      expect(query(q: "boom").runs.map(&:id)).to eq([ run_failed.id ])
      expect(query(status: "invalid").runs.size).to eq(3)
    end
  end

  it "respects branch RLS scope" do
    result = OmniModa::TenantContext.with(tenant, branch: hq) { query }

    expect(result.runs.map(&:id)).to contain_exactly(run_completed.id, run_failed.id)
  end

  it "fails closed outside tenant context and isolates other tenants" do
    expect(query.runs).to be_empty

    other_tenant = other_tenant_run.tenant
    result = within_tenant(other_tenant) do
      QueryBus.ask(described_class, scope: other_tenant.agent_runs, tenant: other_tenant, params: {})
    end
    expect(result.runs.map(&:id)).to eq([ other_tenant_run.id ])
  end
end
