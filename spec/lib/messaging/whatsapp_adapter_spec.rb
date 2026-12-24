# frozen_string_literal: true

require "rails_helper"

RSpec.describe Messaging::WhatsappAdapter do
  let(:tenant) { create(:tenant, whatsapp_driver: "wuzapi") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }

  def with_env(name, value)
    previous = ENV[name]
    ENV[name] = value
    yield
  ensure
    ENV[name] = previous
  end

  it "parses WuzAPI webhook payloads with media and SKU extraction" do
    adapter = described_class.new(tenant: tenant, branch: branch, driver: "wuzapi")
    payload = {
      "event" => "Message",
      "data" => {
        "Info" => { "Chat" => "5511999990000", "Sender" => "5511999990000", "ID" => "wamid-1" },
        "Message" => { "conversation" => "Oi, quero comprar SKU: VEST-001" },
        "PushName" => "Ana",
        "Timestamp" => 1_735_000_000
      }
    }

    messages = adapter.parse_webhook(payload)

    expect(messages.size).to eq(1)
    message = messages.first
    expect(message.channel).to eq("whatsapp")
    expect(message.external_user_id).to eq("5511999990000")
    expect(message.customer_name).to eq("Ana")
    expect(message.external_message_id).to eq("wamid-1")
    expect(message.text).to eq("Oi, quero comprar SKU: VEST-001")
    expect(message.sku).to eq("VEST-001")
    expect(message.metadata["raw_event_type"]).to eq("whatsapp_wuzapi")
    expect(message.raw_payload).to include("event" => "Message")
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
    message = messages.first
    expect(message.external_user_id).to eq("5511888880000")
    expect(message.customer_name).to eq("Beatriz")
    expect(message.external_message_id).to eq("wamid-meta-1")
    expect(message.text).to eq("Bom dia!")
    expect(message.metadata["raw_event_type"]).to eq("whatsapp_meta")
  end

  it "selects the driver from the tenant and stubs delivery in test" do
    conversation = create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511999990000")
    adapter = described_class.new(tenant: tenant, branch: branch)

    expect(adapter.driver).to be_a(Messaging::WhatsappAdapter::WuzapiDriver)
    result = adapter.send_text(conversation: conversation, text: "Olá!")
    expect(result.success).to be(true)
  end

  it "sends WuzAPI text and media messages using tenant credentials and redacts tokens" do
    tenant.update!(whatsapp_base_url: "https://wuzapi.test", whatsapp_access_token: "wuzapi-secret")
    conversation = create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511999990000")
    adapter = described_class.new(tenant: tenant, branch: branch, driver: "wuzapi")
    stub_request(:post, "https://wuzapi.test/chat/send/text")
      .with(headers: { "token" => "wuzapi-secret" },
            body: JSON.generate({ Phone: "5511999990000", Body: "Olá!", Id: "wuzapi-id" }))
      .to_return(status: 200, body: { id: "wuzapi-out-1" }.to_json, headers: { "Content-Type" => "application/json" })
    stub_request(:post, "https://wuzapi.test/chat/send/image")
      .with(body: JSON.generate({ Phone: "5511999990000", Image: "https://cdn.test/a.jpg", Caption: "Foto", Id: "wuzapi-img" }))
      .to_return(status: 200, body: { id: "wuzapi-out-2" }.to_json, headers: { "Content-Type" => "application/json" })

    with_env("WHATSAPP_STUB", "false") do
      text = adapter.send_text(conversation: conversation, text: "Olá!", external_message_id: "wuzapi-id")
      media = adapter.send_media(conversation: conversation, media_url: "https://cdn.test/a.jpg",
                                 text: "Foto", external_message_id: "wuzapi-img")
      expect(text.success).to be(true)
      expect(text.external_message_id).to eq("wuzapi-out-1")
      expect(media.success).to be(true)
      expect(media.external_message_id).to eq("wuzapi-out-2")
    end
    expect(tenant.inspect).not_to include("wuzapi-secret")
    expect(adapter.inspect).not_to include("wuzapi-secret")
  end

  it "sends Meta Cloud text and media messages with the access token" do
    tenant.update!(whatsapp_driver: "meta_cloud", whatsapp_phone_number_id: "pn-123",
                   whatsapp_access_token: "meta-secret-token")
    conversation = create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511888880000")
    adapter = described_class.new(tenant: tenant, branch: branch, driver: "meta_cloud")
    stub_request(:post, "https://graph.facebook.com/v23.0/pn-123/messages")
      .with(headers: { "Authorization" => "Bearer meta-secret-token" },
            body: JSON.generate({
              messaging_product: "whatsapp", to: "5511888880000", type: "text", text: { body: "Olá!" }
            }))
      .to_return(status: 200, body: { messages: [ { id: "meta-out-1" } ] }.to_json,
                 headers: { "Content-Type" => "application/json" })
    stub_request(:post, "https://graph.facebook.com/v23.0/pn-123/messages")
      .with(body: JSON.generate({
        messaging_product: "whatsapp", to: "5511888880000", type: "image",
        image: { link: "https://cdn.test/a.jpg" }, caption: "Foto"
      }))
      .to_return(status: 200, body: { messages: [ { id: "meta-out-2" } ] }.to_json,
                 headers: { "Content-Type" => "application/json" })

    with_env("WHATSAPP_STUB", "false") do
      text = adapter.send_text(conversation: conversation, text: "Olá!")
      media = adapter.send_media(conversation: conversation, media_url: "https://cdn.test/a.jpg", text: "Foto")
      expect(text.success).to be(true)
      expect(text.external_message_id).to eq("meta-out-1")
      expect(media.success).to be(true)
      expect(media.external_message_id).to eq("meta-out-2")
    end
    expect(tenant.inspect).not_to include("meta-secret-token")
  end

  it "redacts delivery errors and honors WHATSAPP_STUB=true" do
    tenant.update!(whatsapp_base_url: "https://wuzapi.test", whatsapp_access_token: "wuzapi-secret")
    conversation = create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511999990000")
    adapter = described_class.new(tenant: tenant, branch: branch, driver: "wuzapi")
    stub_request(:post, "https://wuzapi.test/chat/send/text")
      .to_return(status: 500, body: "token wuzapi-secret failed")

    with_env("WHATSAPP_STUB", "false") do
      result = adapter.send_text(conversation: conversation, text: "Olá!")
      expect(result.success).to be(false)
      expect(result.error).not_to include("wuzapi-secret")
    end

    with_env("WHATSAPP_STUB", "true") do
      expect(adapter.send_text(conversation: conversation, text: "Olá!").success).to be(true)
    end
  end

  it "rejects unknown drivers" do
    adapter = described_class.new(tenant: tenant, branch: branch, driver: "unknown")

    expect { adapter.driver }.to raise_error(Messaging::Errors::InvalidAdapterError)
  end
end
