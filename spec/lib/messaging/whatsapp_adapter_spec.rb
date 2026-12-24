# frozen_string_literal: true

require "rails_helper"

RSpec.describe Messaging::WhatsappAdapter do
  let(:tenant) { create(:tenant, whatsapp_driver: "wuzapi") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }

  it "parses WuzAPI webhook payloads" do
    adapter = described_class.new(tenant: tenant, branch: branch, driver: "wuzapi")
    payload = {
      "event" => "Message",
      "data" => {
        "Info" => { "Chat" => "5511999990000", "Sender" => "5511999990000", "ID" => "wamid-1" },
        "Message" => { "conversation" => "Oi, quero comprar" },
        "PushName" => "Ana",
        "Timestamp" => 1_735_000_000
      }
    }

    messages = adapter.parse_webhook(payload)

    expect(messages.size).to eq(1)
    expect(messages.first.channel).to eq("whatsapp")
    expect(messages.first.external_thread_id).to eq("5511999990000")
    expect(messages.first.external_message_id).to eq("wamid-1")
    expect(messages.first.sender_name).to eq("Ana")
    expect(messages.first.body).to eq("Oi, quero comprar")
  end

  it "parses Meta Cloud API webhook payloads" do
    adapter = described_class.new(tenant: tenant, branch: branch, driver: "meta_cloud")
    payload = {
      "entry" => [ {
        "changes" => [ {
          "value" => {
            "contacts" => [ { "wa_id" => "5511888880000", "profile" => { "name" => "Beatriz" } } ],
            "messages" => [ {
              "from" => "5511888880000",
              "id" => "wamid-meta-1",
              "timestamp" => "1735000000",
              "type" => "text",
              "text" => { "body" => "Bom dia!" }
            } ]
          }
        } ]
      } ]
    }

    messages = adapter.parse_webhook(payload)

    expect(messages.size).to eq(1)
    expect(messages.first.sender_id).to eq("5511888880000")
    expect(messages.first.sender_name).to eq("Beatriz")
    expect(messages.first.external_message_id).to eq("wamid-meta-1")
    expect(messages.first.body).to eq("Bom dia!")
  end

  it "selects the driver from the tenant and stubs delivery in test" do
    conversation = create(:conversation, tenant: tenant, branch: branch, contact_external_id: "5511999990000")
    adapter = described_class.new(tenant: tenant, branch: branch)

    expect(adapter.driver).to be_a(Messaging::WhatsappAdapter::WuzapiDriver)
    result = adapter.send_message(conversation: conversation, body: "Olá!")
    expect(result.success).to be(true)
  end

  it "rejects unknown drivers" do
    adapter = described_class.new(tenant: tenant, branch: branch, driver: "unknown")

    expect { adapter.driver }.to raise_error(Messaging::Errors::InvalidAdapterError)
  end
end
