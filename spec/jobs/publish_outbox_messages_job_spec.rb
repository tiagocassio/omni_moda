# frozen_string_literal: true

require "rails_helper"

RSpec.describe PublishOutboxMessagesJob, type: :job do
  it "publishes pending outbox messages" do
    allow(OutboxPublisher).to receive(:publish_pending!)

    described_class.perform_now

    expect(OutboxPublisher).to have_received(:publish_pending!)
  end
end
