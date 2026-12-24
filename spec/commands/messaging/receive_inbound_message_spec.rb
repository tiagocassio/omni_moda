# frozen_string_literal: true

require "rails_helper"

RSpec.describe Messaging::Commands::ReceiveInboundMessage do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant) }
  let!(:variant) { create(:product_variant, product: product, branch: branch, sku: "VEST-001") }

  before do
    within_tenant(tenant) { tenant.update!(ai_agent_enabled: false) }
    allow(Ai::HandleIncomingMessageService).to receive(:call).and_call_original
    allow(Turbo::StreamsChannel).to receive(:broadcast_append_to)
  end

  def inbound(**attributes)
    Messaging::InboundMessage.new(**{
      channel: "instagram",
      external_user_id: "ig-sender-1",
      customer_name: "Ana",
      external_message_id: "mid-1",
      text: "Quero o vestido SKU: VEST-001",
      instagram_media_id: "media-1",
      comment_id: "comment-1",
      raw_payload: { "object" => "instagram" },
      metadata: { "raw_event_type" => "instagram_comment" }
    }.merge(attributes))
  end

  it "creates the conversation, inbound message, metadata, domain events and calls the AI hook" do
    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, tenant: tenant, branch: branch, inbound: inbound)
    end

    expect(result.success).to be(true)
    expect(result.created_conversation).to be(true)
    expect(result.created_message).to be(true)
    expect(result.conversation).to be_persisted
    expect(result.conversation.channel).to eq("instagram")
    expect(result.conversation.external_user_id).to eq("ig-sender-1")
    expect(result.conversation.customer_name).to eq("Ana")
    expect(result.conversation.product_variant_id).to eq(variant.id)
    expect(result.conversation.instagram_media_id).to eq("media-1")
    expect(result.message.direction).to eq("inbound")
    expect(result.message.status).to eq("received")
    expect(result.message.content).to eq("Quero o vestido SKU: VEST-001")
    expect(result.message.media_url).to be_nil
    expect(result.message.metadata).to include(
      "instagram_media_id" => "media-1",
      "sku" => "VEST-001",
      "comment_id" => "comment-1",
      "raw_event_type" => "instagram_comment"
    )

    expect(Ai::HandleIncomingMessageService).to have_received(:call)
      .with(conversation: result.conversation, message: result.message)
    expect(Turbo::StreamsChannel).to have_received(:broadcast_append_to).with(
      result.conversation,
      target: "conversation_messages",
      partial: "admin/conversations/message",
      locals: { message: result.message }
    )

    within_tenant(tenant, branch: branch) do
      expect(DomainEvent.where(event_type: "conversation.opened").count).to eq(1)
      expect(DomainEvent.where(event_type: "message.received").count).to eq(1)
      expect(OutboxMessage.where(status: "pending").count).to eq(2)
      expect(OutboxMessage.find_by(event_type: "message.received").topic).to eq("message-received")
      expect(DomainEvent.find_by(event_type: "message.received").branch_id).to eq(branch.id)
    end
  end

  it "is idempotent for repeated external message ids" do
    first = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, tenant: tenant, branch: branch, inbound: inbound)
    end
    second = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, tenant: tenant, branch: branch, inbound: inbound)
    end

    expect(first.success).to be(true)
    expect(second.success).to be(true)
    expect(second.created_conversation).to be(false)
    expect(second.created_message).to be(false)
    expect(second.conversation.id).to eq(first.conversation.id)
    expect(second.message.id).to eq(first.message.id)
    expect(Ai::HandleIncomingMessageService).to have_received(:call).once
    expect(Turbo::StreamsChannel).to have_received(:broadcast_append_to).once

    within_tenant(tenant, branch: branch) do
      expect(Conversation.count).to eq(1)
      expect(Message.count).to eq(1)
      expect(DomainEvent.where(event_type: "message.received").count).to eq(1)
      expect(Conversation.first.unread_count).to eq(1)
    end
  end

  it "marks the conversation for human handoff when requested" do
    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, tenant: tenant, branch: branch,
                          inbound: inbound(handoff_requested: true))
    end

    expect(result.success).to be(true)
    expect(result.conversation.status).to eq("handoff")

    within_tenant(tenant, branch: branch) do
      expect(DomainEvent.where(event_type: "conversation.handoff_requested").count).to eq(1)
    end
  end

  it "persists media-only inbound messages and records opt-in consent" do
    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(
        described_class,
        tenant: tenant,
        branch: branch,
        inbound: inbound(text: "", media_url: "https://cdn.test/media.jpg",
                         metadata: { "opt_in_try_on_at" => "2026-12-24T10:00:00Z" })
      )
    end

    expect(result.success).to be(true)
    expect(result.message.content).to eq("")
    expect(result.message.media_url).to eq("https://cdn.test/media.jpg")
    expect(result.conversation.last_message_preview).to eq("[Mídia]")
    expect(result.conversation.opt_in_try_on_at).to be_present
  end

  it "rolls back and returns a failure when the inbound content and media are blank" do
    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, tenant: tenant, branch: branch,
                          inbound: inbound(text: "", media_url: nil))
    end

    expect(result.success).to be(false)
    expect(result.message.errors[:content]).to be_present
    within_tenant(tenant, branch: branch) do
      expect(Conversation.count).to eq(0)
      expect(Message.count).to eq(0)
    end
  end
end
