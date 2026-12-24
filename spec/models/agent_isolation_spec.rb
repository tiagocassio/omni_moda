# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Agent runs RLS isolation" do
  let(:tenant_a) { create(:tenant, slug: "agent-a") }
  let(:tenant_b) { create(:tenant, slug: "agent-b") }
  let!(:hq_a) { within_tenant(tenant_a) { tenant_a.headquarters_branch } }
  let!(:second_branch_a) { create(:branch, tenant: tenant_a, name: "Filial IA", slug: "filial-ia") }
  let!(:hq_b) { within_tenant(tenant_b) { tenant_b.headquarters_branch } }
  let!(:conversation_hq_a) { create(:conversation, tenant: tenant_a, branch: hq_a, external_user_id: "agent-user-hq") }
  let!(:conversation_second_a) do
    create(:conversation, tenant: tenant_a, branch: second_branch_a, external_user_id: "agent-user-second")
  end
  let!(:conversation_hq_b) { create(:conversation, tenant: tenant_b, branch: hq_b, external_user_id: "agent-user-b") }

  let!(:run_hq_a) do
    create(:agent_run, tenant: tenant_a, branch: hq_a, conversation: conversation_hq_a)
  end
  let!(:run_second_a) do
    create(:agent_run, tenant: tenant_a, branch: second_branch_a, conversation: conversation_second_a)
  end
  let!(:run_hq_b) do
    create(:agent_run, tenant: tenant_b, branch: hq_b, conversation: conversation_hq_b)
  end
  let!(:call_hq_a) { create(:agent_tool_call, agent_run: run_hq_a, tenant: tenant_a, branch: hq_a) }
  let!(:call_second_a) { create(:agent_tool_call, agent_run: run_second_a, tenant: tenant_a, branch: second_branch_a) }
  let!(:call_hq_b) { create(:agent_tool_call, agent_run: run_hq_b, tenant: tenant_b, branch: hq_b) }

  before do
    skip "RLS not enforced for superuser" if bypass_rls?
  end

  def bypass_rls?
    ActiveRecord::Base.connection.select_value(
      "SELECT rolsuper OR rolbypassrls FROM pg_roles WHERE rolname = current_user"
    )
  end

  it "fails closed without tenant context" do
    expect(AgentRun.count).to eq(0)
    expect(AgentToolCall.count).to eq(0)
  end

  it "isolates tenants and branches" do
    within_tenant(tenant_a) do
      expect(AgentRun.pluck(:id)).to contain_exactly(run_hq_a.id, run_second_a.id)
      expect(AgentToolCall.pluck(:id)).to contain_exactly(call_hq_a.id, call_second_a.id)
      expect(AgentRun.find_by(id: run_hq_b.id)).to be_nil
      expect(AgentToolCall.find_by(id: call_hq_b.id)).to be_nil
    end

    OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
      expect(AgentRun.pluck(:id)).to eq([ run_hq_a.id ])
      expect(AgentToolCall.pluck(:id)).to eq([ call_hq_a.id ])
    end

    OmniModa::TenantContext.with(tenant_a, branch: second_branch_a) do
      expect(AgentRun.pluck(:id)).to eq([ run_second_a.id ])
      expect(AgentToolCall.pluck(:id)).to eq([ call_second_a.id ])
    end
  end

  it "rejects inserting runs and tool calls in another branch or tenant" do
    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        AgentRun.new(
          tenant: tenant_a, branch: second_branch_a, conversation: conversation_second_a,
          status: "completed", prompt_tokens: 0, completion_tokens: 0, tool_calls_count: 0, latency_milliseconds: 0
        ).save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)

    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        AgentToolCall.new(
          tenant: tenant_a, branch: second_branch_a, agent_run: run_second_a, tool_name: "search_catalog",
          arguments_json: {}, result_json: {}, duration_milliseconds: 1, status: "ok"
        ).save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)

    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        AgentRun.new(
          tenant: tenant_b, branch: hq_b, conversation: conversation_hq_b,
          status: "completed", prompt_tokens: 0, completion_tokens: 0, tool_calls_count: 0, latency_milliseconds: 0
        ).save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "cannot read or mutate another branch through the active scope" do
    deleted = OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
      [
        AgentToolCall.where(id: call_second_a.id).delete_all,
        AgentRun.where(id: run_second_a.id).update_all(status: "failed")
      ]
    end

    expect(deleted).to eq([ 0, 0 ])
    within_tenant(tenant_a) do
      expect(AgentToolCall.exists?(call_second_a.id)).to be(true)
      expect(AgentRun.find(run_second_a.id).status).to eq("completed")
    end
  end

  it "uses uuid casts in the RLS policies" do
    %i[agent_runs agent_tool_calls].each do |table|
      sql = OmniModa::TenantRlsPolicies.tenant_table_policies_for(table)
      expect(sql).to include("::uuid")
      expect(sql).to include("::uuid[]")
      expect(sql).not_to include("::bigint")
    end
  end
end
