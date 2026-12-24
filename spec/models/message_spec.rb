# frozen_string_literal: true

require "rails_helper"

RSpec.describe Message, type: :model do
  let(:tenant) { create(:tenant) }
  let(:conversation) { create(:conversation, tenant: tenant) }

  it "requires a body and matches the conversation branch" do
    message = build(:message, tenant: tenant, conversation: conversation, branch: conversation.branch, body: " ")

    within_tenant(tenant) do
      expect(message).not_to be_valid
      expect(message.errors[:body]).to be_present
    end
  end

  it "rejects a branch that differs from the conversation branch" do
    other_branch = create(:branch, tenant: tenant)
    message = build(:message, tenant: tenant, conversation: conversation, branch: other_branch)

    within_tenant(tenant) do
      expect(message).not_to be_valid
      expect(message.errors[:conversation]).to be_present
    end
  end

  it "deduplicates external message ids per branch" do
    existing = create(:message, tenant: tenant, conversation: conversation, external_message_id: "ext-1")
    duplicate = build(:message, tenant: tenant, conversation: conversation, external_message_id: "ext-1")

    within_tenant(tenant) do
      expect(existing).to be_persisted
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:external_message_id]).to be_present
    end
  end

  it "inherits tenant and branch from the conversation" do
    message = described_class.new(conversation: conversation, direction: "inbound", body: "Oi")

    within_tenant(tenant) do
      expect(message).to be_valid
      expect(message.tenant_id).to eq(tenant.id)
      expect(message.branch_id).to eq(conversation.branch_id)
    end
  end
end
