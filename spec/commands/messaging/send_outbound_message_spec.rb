# frozen_string_literal: true

require "rails_helper"

RSpec.describe Messaging::Commands::SendOutboundMessage do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:conversation) { create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511999990000") }

  it "queues, sends and records the outbound message" do
    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, conversation: conversation, content: "Olá! Já enviamos.", sender_name: "Equipe")
    end

    expect(result.success).to be(true)
    expect(result.message).to be_persisted
    expect(result.message.direction).to eq("outbound")
    expect(result.message.status).to eq("sent")
    expect(result.message.content).to eq("Olá! Já enviamos.")
    expect(result.message.sent_at).to be_present
    expect(result.message.external_message_id).to be_present

    within_tenant(tenant, branch: branch) do
      reloaded = Conversation.find(conversation.id)
      expect(reloaded.last_message_preview).to eq("Olá! Já enviamos.")
      expect(reloaded.unread_count).to eq(0)
      expect(DomainEvent.where(event_type: "message.sent").count).to eq(1)
      expect(OutboxMessage.where(status: "pending").count).to eq(1)
    end
  end

  it "marks the message as failed when the adapter rejects delivery" do
    adapter = instance_double(
      Messaging::WhatsappAdapter,
      send_text: Messaging::DeliveryResult.new(success: false, external_message_id: nil, error: "Provider down")
    )
    allow(Messaging::AdapterFactory).to receive(:for_conversation).and_return(adapter)

    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, conversation: conversation, content: "Tentativa")
    end

    expect(result.success).to be(false)
    expect(result.message.status).to eq("failed")
    expect(result.message.error_message).to eq("Provider down")
    within_tenant(tenant, branch: branch) do
      expect(DomainEvent.where(event_type: "message.sent").count).to eq(0)
    end
  end

  it "returns validation errors without calling the adapter for blank content" do
    expect(Messaging::AdapterFactory).not_to receive(:for_conversation)

    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, conversation: conversation, content: "  ")
    end

    expect(result.success).to be(false)
    expect(result.message.errors[:content]).to be_present
    expect(result.message).not_to be_persisted
  end

  it "enforces the reply policy for manual replies" do
    user = create(:user)
    create_membership(tenant: tenant, user: user, role: "stock_operator", branches: [ branch ])

    expect do
      within_tenant(tenant, branch: branch) do
        CommandBus.dispatch(described_class, conversation: conversation, content: "Sem permissão", actor: user)
      end
    end.to raise_error(Pundit::NotAuthorizedError)
  end

  it "allows a sales attendant with reply permission to send" do
    user = create(:user)
    create_membership(tenant: tenant, user: user, role: "sales_attendant", branches: [ branch ])

    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, conversation: conversation, content: "Resposta autorizada", actor: user)
    end

    expect(result.success).to be(true)
    expect(result.message.content).to eq("Resposta autorizada")
  end
end
