# frozen_string_literal: true

require "rails_helper"

RSpec.describe Messaging::InboundMessage do
  it "normalizes fields and defaults" do
    message = described_class.new(
      channel: "instagram",
      external_thread_id: "  ig-thread  ",
      body: "  Olá  ",
      handoff_requested: "true"
    )

    expect(message.channel).to eq("instagram")
    expect(message.external_thread_id).to eq("ig-thread")
    expect(message.body).to eq("Olá")
    expect(message.external_message_id).to be_nil
    expect(message.metadata).to eq({})
    expect(message.handoff_requested?).to be(true)
    expect(message.received_at).to be_a(Time)
  end

  it "parses received_at strings" do
    message = described_class.new(
      channel: "whatsapp",
      external_thread_id: "5511",
      received_at: "2026-12-24T10:30:00Z"
    )

    expect(message.received_at.utc.hour).to eq(10)
  end
end
