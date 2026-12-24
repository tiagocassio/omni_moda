# frozen_string_literal: true

require "rails_helper"

RSpec.describe Messaging::InstagramAdapter do
  let(:tenant) { create(:tenant, ig_user_id: "1784") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  subject(:adapter) { described_class.new(tenant: tenant, branch: branch) }

  it "parses Instagram messaging webhook payloads and skips echoes" do
    payload = {
      "entry" => [ {
        "id" => "1784",
        "messaging" => [
          {
            "sender" => { "id" => "ig-sender-1", "name" => "Ana" },
            "timestamp" => 1_735_000_000_000,
            "message" => { "mid" => "mid-1", "text" => "Ainda tem o vestido?" },
            "ig_media_id" => "media-1",
            "sku" => "VEST-001"
          },
          {
            "sender" => { "id" => "ig-sender-1" },
            "message" => { "mid" => "mid-echo", "text" => "echo", "is_echo" => true }
          }
        ]
      } ]
    }

    messages = adapter.parse_webhook(payload)

    expect(messages.size).to eq(1)
    message = messages.first
    expect(message.channel).to eq("instagram")
    expect(message.external_thread_id).to eq("ig-sender-1")
    expect(message.external_message_id).to eq("mid-1")
    expect(message.sender_name).to eq("Ana")
    expect(message.body).to eq("Ainda tem o vestido?")
    expect(message.ig_media_id).to eq("media-1")
    expect(message.sku).to eq("VEST-001")
  end

  it "stubs outbound delivery when credentials are absent in test" do
    conversation = create(:conversation, :instagram, tenant: tenant, branch: branch, contact_external_id: "ig-sender-1")

    result = adapter.send_message(conversation: conversation, body: "Olá!")

    expect(result.success).to be(true)
    expect(result.external_message_id).to be_present
    expect(result.error).to be_nil
  end
end
