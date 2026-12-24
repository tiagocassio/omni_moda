# frozen_string_literal: true

require "rails_helper"

RSpec.describe Messaging::InboundMessage do
  it "normalizes fields and defaults" do
    message = described_class.new(
      channel: "instagram",
      external_user_id: "  ig-user  ",
      customer_name: "  Ana  ",
      external_message_id: "  mid-1  ",
      text: "  Olá  ",
      media_url: "  https://cdn.test/a.jpg  ",
      instagram_media_id: "media-1",
      comment_id: "comment-1",
      raw_payload: { "object" => "instagram" },
      metadata: { handoff_requested: "true" }
    )

    expect(message.channel).to eq("instagram")
    expect(message.external_user_id).to eq("ig-user")
    expect(message.customer_name).to eq("Ana")
    expect(message.external_message_id).to eq("mid-1")
    expect(message.text).to eq("Olá")
    expect(message.media_url).to eq("https://cdn.test/a.jpg")
    expect(message.instagram_media_id).to eq("media-1")
    expect(message.comment_id).to eq("comment-1")
    expect(message.raw_payload).to eq({ "object" => "instagram" })
    expect(message.metadata).to eq({ "handoff_requested" => "true" })
    expect(message.received_at).to be_a(Time)
  end

  it "extracts the SKU automatically from the message text" do
    expect(described_class.new(channel: "whatsapp", external_user_id: "5511", text: "Quero o SKU: VEST-001").sku)
      .to eq("VEST-001")
    expect(described_class.new(channel: "instagram", external_user_id: "ig-1", text: "sku #ABC-42").sku)
      .to eq("ABC-42")
    expect(described_class.new(channel: "instagram", external_user_id: "ig-1", text: "Sem código").sku).to be_nil
  end

  it "prefers an explicit SKU over the text extraction" do
    message = described_class.new(channel: "whatsapp", external_user_id: "5511", text: "SKU VEST-001", sku: "CUSTOM-9")

    expect(message.sku).to eq("CUSTOM-9")
  end

  it "parses received_at strings" do
    message = described_class.new(
      channel: "whatsapp",
      external_user_id: "5511",
      received_at: "2026-12-24T10:30:00Z"
    )

    expect(message.received_at.utc.hour).to eq(10)
  end

  it "marks handoff requests" do
    expect(described_class.new(channel: "whatsapp", external_user_id: "5511", handoff_requested: "true"))
      .to be_handoff_requested
  end
end
