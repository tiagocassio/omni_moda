# frozen_string_literal: true

require "rails_helper"

RSpec.describe Messaging::InstagramAdapter do
  let(:tenant) { create(:tenant, instagram_user_id: "1784") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  subject(:adapter) { described_class.new(tenant: tenant, branch: branch) }

  def with_env(name, value)
    previous = ENV[name]
    ENV[name] = value
    yield
  ensure
    ENV[name] = previous
  end

  it "parses Direct messages and skips echoes" do
    payload = {
      "object" => "instagram",
      "entry" => [ {
        "id" => "1784",
        "messaging" => [
          {
            "sender" => { "id" => "ig-user-1", "name" => "Ana" },
            "timestamp" => 1_735_000_000_000,
            "message" => { "mid" => "mid-1", "text" => "Ainda tem o vestido? SKU VEST-001" },
            "instagram_media_id" => "media-1"
          },
          {
            "sender" => { "id" => "ig-user-1" },
            "message" => { "mid" => "mid-echo", "text" => "echo", "is_echo" => true }
          }
        ]
      } ]
    }

    messages = adapter.parse_webhook(payload)

    expect(messages.size).to eq(1)
    message = messages.first
    expect(message.channel).to eq("instagram")
    expect(message.external_user_id).to eq("ig-user-1")
    expect(message.customer_name).to eq("Ana")
    expect(message.external_message_id).to eq("mid-1")
    expect(message.text).to eq("Ainda tem o vestido? SKU VEST-001")
    expect(message.sku).to eq("VEST-001")
    expect(message.instagram_media_id).to eq("media-1")
    expect(message.comment_id).to be_nil
    expect(message.metadata["raw_event_type"]).to eq("instagram_direct")
    expect(message.raw_payload).to include("object" => "instagram")
  end

  it "parses comment webhooks with comment_id and instagram_media_id" do
    payload = {
      "object" => "instagram",
      "entry" => [ {
        "id" => "1784",
        "changes" => [ {
          "field" => "comments",
          "value" => {
            "id" => "comment-1",
            "text" => "Quanto custa o SKU: VEST-002?",
            "from" => { "id" => "ig-user-2", "username" => "beatriz" },
            "media" => { "id" => "media-42" }
          }
        } ]
      } ]
    }

    messages = adapter.parse_webhook(payload)

    expect(messages.size).to eq(1)
    message = messages.first
    expect(message.external_user_id).to eq("ig-user-2")
    expect(message.customer_name).to eq("beatriz")
    expect(message.external_message_id).to eq("comment-1")
    expect(message.comment_id).to eq("comment-1")
    expect(message.instagram_media_id).to eq("media-42")
    expect(message.sku).to eq("VEST-002")
    expect(message.metadata["raw_event_type"]).to eq("instagram_comment")
  end

  it "stubs outbound delivery in test when credentials are absent" do
    conversation = create(:conversation, :instagram, tenant: tenant, branch: branch, external_user_id: "ig-user-1")

    result = adapter.send_text(conversation: conversation, text: "Olá!")

    expect(result.success).to be(true)
    expect(result.external_message_id).to be_present
    expect(result.error).to be_nil
  end

  it "honors INSTAGRAM_STUB=true even when credentials are configured" do
    tenant.update!(instagram_access_token: "ig-secret")

    with_env("INSTAGRAM_STUB", "true") do
      conversation = create(:conversation, :instagram, tenant: tenant, branch: branch, external_user_id: "ig-user-1")
      result = adapter.send_text(conversation: conversation, text: "Olá!")

      expect(result.success).to be(true)
      expect(WebMock).not_to have_requested(:post, %r{graph\.facebook\.com})
    end
  end

  it "sends Direct text messages through the Graph API with the bearer token" do
    tenant.update!(instagram_access_token: "ig-secret-token")
    conversation = create(:conversation, :instagram, tenant: tenant, branch: branch, external_user_id: "ig-user-1")
    stub_request(:post, "https://graph.facebook.com/v23.0/1784/messages")
      .with(
        headers: { "Authorization" => "Bearer ig-secret-token", "Content-Type" => "application/json" },
        body: JSON.generate({ recipient: { id: "ig-user-1" }, message: { text: "Olá!" } })
      )
      .to_return(status: 200, body: { message_id: "ig-out-1" }.to_json, headers: { "Content-Type" => "application/json" })

    with_env("INSTAGRAM_STUB", "false") do
      result = adapter.send_text(conversation: conversation, text: "Olá!")
      expect(result.success).to be(true)
      expect(result.external_message_id).to eq("ig-out-1")
    end
    expect(WebMock).to have_requested(:post, "https://graph.facebook.com/v23.0/1784/messages").once
  end

  it "sends media messages and comment replies" do
    tenant.update!(instagram_access_token: "ig-secret-token")
    conversation = create(:conversation, :instagram, tenant: tenant, branch: branch, external_user_id: "ig-user-1")
    stub_request(:post, "https://graph.facebook.com/v23.0/1784/messages")
      .with(body: JSON.generate({
        recipient: { id: "ig-user-1" },
        message: { attachment: { type: "image", payload: { url: "https://cdn.test/a.jpg" } } }
      }))
      .to_return(status: 200, body: { message_id: "ig-media-1" }.to_json, headers: { "Content-Type" => "application/json" })
    stub_request(:post, "https://graph.facebook.com/v23.0/comment-1/replies")
      .with(body: JSON.generate({ message: "Respondendo comentário" }))
      .to_return(status: 200, body: { id: "comment-reply-1" }.to_json, headers: { "Content-Type" => "application/json" })

    with_env("INSTAGRAM_STUB", "false") do
      media = adapter.send_media(conversation: conversation, media_url: "https://cdn.test/a.jpg")
      reply = adapter.send_text(conversation: conversation, text: "Respondendo comentário", comment_id: "comment-1")
      expect(media.success).to be(true)
      expect(media.external_message_id).to eq("ig-media-1")
      expect(reply.success).to be(true)
      expect(reply.external_message_id).to eq("comment-reply-1")
    end
  end

  it "redacts credentials from errors and inspect output" do
    tenant.update!(instagram_access_token: "ig-secret-token")
    conversation = create(:conversation, :instagram, tenant: tenant, branch: branch, external_user_id: "ig-user-1")
    stub_request(:post, "https://graph.facebook.com/v23.0/1784/messages")
      .to_return(status: 500, body: "token ig-secret-token failed")

    with_env("INSTAGRAM_STUB", "false") do
      result = adapter.send_text(conversation: conversation, text: "Olá!")
      expect(result.success).to be(false)
      expect(result.error).not_to include("ig-secret-token")
    end
    expect(tenant.inspect).not_to include("ig-secret-token")
    expect(adapter.inspect).not_to include("ig-secret-token")
  end
end
