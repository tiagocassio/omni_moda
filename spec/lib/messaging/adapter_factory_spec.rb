# frozen_string_literal: true

require "rails_helper"

RSpec.describe Messaging::AdapterFactory do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }

  it "builds the adapter for a channel" do
    expect(described_class.for_channel("instagram", tenant: tenant, branch: branch))
      .to be_a(Messaging::InstagramAdapter)
    expect(described_class.for_channel("whatsapp", tenant: tenant, branch: branch))
      .to be_a(Messaging::WhatsappAdapter)
  end

  it "builds the adapter for a conversation" do
    conversation = create(:conversation, tenant: tenant, branch: branch)

    expect(described_class.for_conversation(conversation)).to be_a(Messaging::WhatsappAdapter)
  end

  it "raises for unsupported channels" do
    expect { described_class.for_channel("email", tenant: tenant, branch: branch) }
      .to raise_error(Messaging::Errors::InvalidAdapterError)
  end
end
