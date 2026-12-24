# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Messaging RLS isolation" do
  let(:tenant_a) { create(:tenant, slug: "messaging-a") }
  let(:tenant_b) { create(:tenant, slug: "messaging-b") }
  let!(:hq_a) { within_tenant(tenant_a) { tenant_a.headquarters_branch } }
  let!(:second_branch_a) { create(:branch, tenant: tenant_a, name: "Filial", slug: "filial") }
  let!(:hq_b) { within_tenant(tenant_b) { tenant_b.headquarters_branch } }
  let!(:conversation_hq_a) { create(:conversation, tenant: tenant_a, branch: hq_a) }
  let!(:conversation_second_a) { create(:conversation, tenant: tenant_a, branch: second_branch_a) }
  let!(:conversation_hq_b) { create(:conversation, tenant: tenant_b, branch: hq_b) }
  let!(:message_hq_a) { create(:message, tenant: tenant_a, conversation: conversation_hq_a, branch: hq_a) }
  let!(:message_second_a) { create(:message, tenant: tenant_a, conversation: conversation_second_a, branch: second_branch_a) }
  let!(:message_hq_b) { create(:message, tenant: tenant_b, conversation: conversation_hq_b, branch: hq_b) }

  before do
    skip "RLS not enforced for superuser" if bypass_rls?
  end

  def bypass_rls?
    ActiveRecord::Base.connection.select_value(
      "SELECT rolsuper OR rolbypassrls FROM pg_roles WHERE rolname = current_user"
    )
  end

  it "fails closed without tenant context" do
    expect(Conversation.count).to eq(0)
    expect(Message.count).to eq(0)
  end

  it "isolates tenants and branches" do
    within_tenant(tenant_a) do
      expect(Conversation.pluck(:id)).to contain_exactly(conversation_hq_a.id, conversation_second_a.id)
      expect(Message.pluck(:id)).to contain_exactly(message_hq_a.id, message_second_a.id)
      expect(Conversation.find_by(id: conversation_hq_b.id)).to be_nil
      expect(Message.find_by(id: message_hq_b.id)).to be_nil
    end

    OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
      expect(Conversation.pluck(:id)).to eq([ conversation_hq_a.id ])
      expect(Message.pluck(:id)).to eq([ message_hq_a.id ])
    end
  end

  it "rejects inserting rows in another branch or tenant" do
    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        conversation = Conversation.new(
          tenant: tenant_a, branch: second_branch_a, channel: "whatsapp",
          external_thread_id: "forbidden-thread", contact_external_id: "5511"
        )
        conversation.save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)

    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        message = Message.new(
          tenant: tenant_b, branch: hq_b, conversation: conversation_hq_b,
          direction: "inbound", body: "cross tenant"
        )
        message.save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end
end
