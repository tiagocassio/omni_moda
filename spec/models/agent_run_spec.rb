# frozen_string_literal: true

require "rails_helper"

RSpec.describe AgentRun, type: :model do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:conversation) { create(:conversation, tenant: tenant, branch: branch) }

  it "validates the status allowlist and counters" do
    run = build(:agent_run, tenant: tenant, branch: branch, conversation: conversation, status: "paused")

    within_tenant(tenant) do
      expect(run).not_to be_valid
      expect(run.errors[:status]).to be_present

      run.assign_attributes(status: "completed", prompt_tokens: -1)
      expect(run).not_to be_valid
      expect(run.errors[:prompt_tokens]).to be_present
    end
  end

  it "rejects a conversation from another branch" do
    other_branch = create(:branch, tenant: tenant, name: "Outra Filial", slug: "outra-filial-run")
    other_conversation = create(:conversation, tenant: tenant, branch: other_branch, external_user_id: "user-other-run")
    run = build(:agent_run, tenant: tenant, branch: branch, conversation: other_conversation)

    within_tenant(tenant) do
      expect(run).not_to be_valid
      expect(run.errors[:conversation]).to be_present
    end
  end

  it "validates that the inbound message belongs to the conversation" do
    other_conversation = create(:conversation, tenant: tenant, branch: branch, external_user_id: "user-other-message")
    other_message = create(:message, tenant: tenant, conversation: other_conversation, branch: branch)
    run = build(:agent_run, tenant: tenant, branch: branch, conversation: conversation, inbound_message: other_message)

    within_tenant(tenant) do
      expect(run).not_to be_valid
      expect(run.errors[:inbound_message]).to be_present
    end
  end

  it "tracks total tokens and exposes status predicates" do
    run = create(:agent_run, tenant: tenant, branch: branch, conversation: conversation, prompt_tokens: 7,
                 completion_tokens: 13)

    expect(run.total_tokens).to eq(20)
    expect(run).to be_completed
  end

  it "destroys tool calls with the run" do
    run = create(:agent_run, tenant: tenant, branch: branch, conversation: conversation)
    create(:agent_tool_call, agent_run: run, tenant: tenant, branch: branch)

    within_tenant(tenant, branch: branch) do
      expect { run.destroy! }.to change(AgentToolCall, :count).by(-1)
    end
  end
end
