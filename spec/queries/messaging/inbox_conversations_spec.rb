# frozen_string_literal: true

require "rails_helper"

RSpec.describe Messaging::Queries::InboxConversations do
  let(:tenant) { create(:tenant) }
  let!(:hq) { within_tenant(tenant) { tenant.headquarters_branch } }
  let!(:second_branch) { create(:branch, tenant: tenant, name: "Filial", slug: "filial-inbox") }

  let!(:whatsapp_conversation) do
    create(:conversation, tenant: tenant, branch: hq, channel: "whatsapp", status: "open",
           external_user_id: "5511999990000", customer_name: "Ana Silva", unread_count: 2,
           last_message_at: 2.hours.ago, last_message_preview: "Quero o vestido")
  end
  let!(:instagram_conversation) do
    create(:conversation, :instagram, tenant: tenant, branch: second_branch, status: "handoff",
           external_user_id: "ig-user-2", customer_name: "Beatriz Costa", last_message_at: 1.hour.ago,
           last_message_preview: "Ainda tem em estoque?")
  end
  let!(:closed_conversation) do
    create(:conversation, tenant: tenant, branch: hq, channel: "whatsapp", status: "closed",
           external_user_id: "5511888880000", customer_name: "Carla", last_message_at: 3.days.ago,
           last_message_preview: "Obrigada!")
  end
  let!(:other_tenant_conversation) do
    create(:conversation, tenant: create(:tenant), customer_name: "Outra loja", last_message_at: Time.current)
  end

  def query(params = {})
    QueryBus.ask(
      described_class,
      scope: tenant.conversations,
      tenant: tenant,
      params: params
    )
  end

  it "lists conversations ordered by most recent with unread/last preview and per-status counts" do
    result = within_tenant(tenant) { query }

    expect(result.conversations.map(&:id)).to eq([
      instagram_conversation.id,
      whatsapp_conversation.id,
      closed_conversation.id
    ])
    expect(result.counts).to include("open" => 1, "handoff" => 1, "closed" => 1)
    expect(result.conversations.find { |c| c.id == whatsapp_conversation.id }.unread_count).to eq(2)
    expect(result.conversations.find { |c| c.id == whatsapp_conversation.id }.last_message_preview)
      .to eq("Quero o vestido")
    expect(result.conversations.map(&:id)).not_to include(other_tenant_conversation.id)
  end

  it "filters by channel, status and search term" do
    within_tenant(tenant) do
      expect(query(channel: "whatsapp").conversations.map(&:id))
        .to contain_exactly(whatsapp_conversation.id, closed_conversation.id)
      expect(query(status: "handoff").conversations.map(&:id)).to eq([ instagram_conversation.id ])
      expect(query(q: "beatriz").conversations.map(&:id)).to eq([ instagram_conversation.id ])
      expect(query(q: "estoque").conversations.map(&:id)).to eq([ instagram_conversation.id ])
    end
  end

  it "ignores unknown filter values" do
    result = within_tenant(tenant) { query(channel: "email", status: "invalid") }

    expect(result.conversations.size).to eq(3)
  end

  it "respects branch RLS scope" do
    result = OmniModa::TenantContext.with(tenant, branch: hq) do
      query
    end

    expect(result.conversations.map(&:id)).to contain_exactly(whatsapp_conversation.id, closed_conversation.id)
  end

  it "projects unread counts, last content and metadata badges from messages" do
    conversation = create(:conversation, tenant: tenant, branch: hq, external_user_id: "user-projection",
                          unread_count: 0, last_message_preview: nil)
    create(:message, tenant: tenant, conversation: conversation, branch: hq,
           content: "Primeira mensagem", metadata: { "sku" => "VEST-001", "instagram_media_id" => "media-9" },
           created_at: 2.minutes.ago)
    create(:message, tenant: tenant, conversation: conversation, branch: hq,
           content: "Segunda mensagem", created_at: 1.minute.ago)

    result = within_tenant(tenant) { query(q: "user-projection") }

    projected = result.conversations.sole
    expect(projected.unread_count).to eq(2)
    expect(projected.last_message_preview).to eq("Segunda mensagem")
    expect(projected.sku).to eq("VEST-001")
    expect(projected.instagram_media_id).to eq("media-9")
  end

  it "fails closed without tenant context and isolates other tenants" do
    expect(query.conversations).to be_empty

    other_tenant = other_tenant_conversation.tenant
    result = within_tenant(other_tenant) do
      QueryBus.ask(described_class, scope: other_tenant.conversations, tenant: other_tenant, params: {})
    end

    expect(result.conversations.map(&:id)).to eq([ other_tenant_conversation.id ])
  end
end
