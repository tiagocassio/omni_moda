# frozen_string_literal: true

require "rails_helper"

RSpec.describe PublishOutboxMessagesJob, type: :job do
  it "publishes pending platform and tenant outbox messages" do
    allow(PlatformOutboxPublisher).to receive(:publish_pending!)
    allow(OutboxPublisher).to receive(:publish_pending!)

    described_class.perform_now

    expect(PlatformOutboxPublisher).to have_received(:publish_pending!)
    expect(OutboxPublisher).to have_received(:publish_pending!)
  end
end
