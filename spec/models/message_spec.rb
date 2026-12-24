# frozen_string_literal: true

require "rails_helper"

RSpec.describe Message, type: :model do
  let(:tenant) { create(:tenant) }
  let(:conversation) { create(:conversation, tenant: tenant) }

  it "requires content unless a media url is present" do
    message = build(:message, tenant: tenant, conversation: conversation, branch: conversation.branch, content: " ")
    media_message = build(:message, tenant: tenant, conversation: conversation, branch: conversation.branch,
                          content: " ", media_url: "https://cdn.test/photo.jpg")

    within_tenant(tenant) do
      expect(message).not_to be_valid
      expect(message.errors[:content]).to be_present
      expect(media_message).to be_valid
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

  it "deduplicates external message ids per tenant" do
    existing = create(:message, tenant: tenant, conversation: conversation, external_message_id: "ext-1")
    other_branch = create(:branch, tenant: tenant, name: "Outra Filial", slug: "outra-filial-msg")
    other_conversation = create(:conversation, tenant: tenant, branch: other_branch, external_user_id: "user-other")
    duplicate = build(:message, tenant: tenant, conversation: other_conversation, branch: other_branch,
                      external_message_id: "ext-1")

    within_tenant(tenant) do
      expect(existing).to be_persisted
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:external_message_id]).to be_present
    end
  end

  it "inherits tenant and branch from the conversation" do
    message = described_class.new(conversation: conversation, direction: "inbound", content: "Oi")

    within_tenant(tenant) do
      expect(message).to be_valid
      expect(message.tenant_id).to eq(tenant.id)
      expect(message.branch_id).to eq(conversation.branch_id)
    end
  end

  it "stores message metadata as jsonb" do
    message = create(:message, tenant: tenant, conversation: conversation,
                     metadata: { "instagram_media_id" => "media-1", "sku" => "VEST-001",
                                 "comment_id" => "comment-1", "raw_event_type" => "instagram_comment" })

    expect(within_tenant(tenant) { message.reload.metadata }).to include(
      "instagram_media_id" => "media-1",
      "sku" => "VEST-001",
      "comment_id" => "comment-1",
      "raw_event_type" => "instagram_comment"
    )
  end
end
