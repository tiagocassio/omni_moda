# frozen_string_literal: true

require "rails_helper"

RSpec.describe Messaging::Commands::ReceiveInboundMessage do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant) }
  let!(:variant) { create(:product_variant, product: product, branch: branch, sku: "VEST-001") }

  def inbound(**attributes)
    Messaging::InboundMessage.new(**{
      channel: "instagram",
      external_thread_id: "ig-thread-1",
      external_message_id: "mid-1",
      sender_id: "ig-sender-1",
      sender_name: "Ana",
      body: "Quero o vestido",
      ig_media_id: "media-1",
      sku: "VEST-001"
    }.merge(attributes))
  end

  before do
    allow(Ai::HandleIncomingMessageService).to receive(:call).and_call_original
  end

  it "creates the conversation, inbound message, domain events and calls the AI hook" do
    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, tenant: tenant, branch: branch, inbound: inbound)
    end

    expect(result.success).to be(true)
    expect(result.created_conversation).to be(true)
    expect(result.created_message).to be(true)
    expect(result.conversation).to be_persisted
    expect(result.conversation.channel).to eq("instagram")
    expect(result.conversation.product_variant_id).to eq(variant.id)
    expect(result.conversation.ig_media_id).to eq("media-1")
    expect(result.message.direction).to eq("inbound")
    expect(result.message.status).to eq("received")

    expect(Ai::HandleIncomingMessageService).to have_received(:call)
      .with(conversation: result.conversation, message: result.message)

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
    expect(result.conversation.status).to eq("handoff_requested")

    within_tenant(tenant, branch: branch) do
      expect(DomainEvent.where(event_type: "conversation.handoff_requested").count).to eq(1)
    end
  end

  it "rolls back and returns a failure when the inbound body is blank" do
    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, tenant: tenant, branch: branch, inbound: inbound(body: ""))
    end

    expect(result.success).to be(false)
    expect(result.message.errors[:body]).to be_present
    within_tenant(tenant, branch: branch) do
      expect(Conversation.count).to eq(0)
      expect(Message.count).to eq(0)
    end
  end
end
