# frozen_string_literal: true

require "rails_helper"

RSpec.describe Messaging::AdapterFactory do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }

  it "builds the adapter for a channel using the public .for interface" do
    expect(described_class.for(tenant: tenant, branch: branch, channel: "instagram"))
      .to be_a(Messaging::InstagramAdapter)
    expect(described_class.for(tenant: tenant, branch: branch, channel: "whatsapp"))
      .to be_a(Messaging::WhatsappAdapter)
  end

  it "keeps the channel and conversation convenience entry points" do
    expect(described_class.for_channel("instagram", tenant: tenant, branch: branch))
      .to be_a(Messaging::InstagramAdapter)

    conversation = create(:conversation, tenant: tenant, branch: branch)
    expect(described_class.for_conversation(conversation)).to be_a(Messaging::WhatsappAdapter)
  end

  it "raises for unsupported channels" do
    expect { described_class.for(tenant: tenant, branch: branch, channel: "email") }
      .to raise_error(Messaging::Errors::InvalidAdapterError)
  end
end
