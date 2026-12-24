# frozen_string_literal: true

require "rails_helper"

RSpec.describe AgentToolCall, type: :model do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:conversation) { create(:conversation, tenant: tenant, branch: branch) }
  let(:run) { create(:agent_run, tenant: tenant, branch: branch, conversation: conversation) }

  it "inherits tenant and branch from the agent run" do
    tool_call = described_class.new(agent_run: run, tool_name: "lookup_product_by_sku",
                                    arguments_json: { "sku" => "VEST-001" },
                                    result_json: { "found" => true }, duration_milliseconds: 5, status: "ok")

    within_tenant(tenant, branch: branch) do
      expect(tool_call).to be_valid
      expect(tool_call.tenant_id).to eq(tenant.id)
      expect(tool_call.branch_id).to eq(branch.id)
    end
  end

  it "requires a tool name and non-negative duration" do
    tool_call = build(:agent_tool_call, agent_run: run, tenant: tenant, branch: branch,
                      tool_name: " ", duration_milliseconds: -1)

    within_tenant(tenant, branch: branch) do
      expect(tool_call).not_to be_valid
      expect(tool_call.errors[:tool_name]).to be_present
      expect(tool_call.errors[:duration_milliseconds]).to be_present
    end
  end

  it "reports success and failure statuses" do
    success = build(:agent_tool_call, agent_run: run, tenant: tenant, branch: branch, status: "ok")
    failure = build(:agent_tool_call, :error, agent_run: run, tenant: tenant, branch: branch)

    expect(success).to be_success
    expect(failure).to be_failed
  end
end
