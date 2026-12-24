# frozen_string_literal: true

require "rails_helper"

RSpec.describe OutboxMessage, type: :model do
  let(:tenant) { create(:tenant) }

  it "validates status inclusion" do
    message = build(:outbox_message, tenant: tenant, status: "unknown")

    expect(message).not_to be_valid
  end

  it "finds pending messages" do
    pending = create(:outbox_message, tenant: tenant)
    create(:outbox_message, tenant: tenant, status: "published")

    within_tenant(tenant) do
      expect(described_class.pending).to contain_exactly(pending)
    end
  end

  it "finds stale publishing messages" do
    stale = create(:outbox_message, tenant: tenant, status: "publishing")
    fresh = create(:outbox_message, tenant: tenant, status: "publishing")

    within_tenant(tenant) do
      stale.update_columns(publishing_claimed_at: 20.minutes.ago, updated_at: 20.minutes.ago)
      fresh.update_columns(publishing_claimed_at: 1.minute.ago, updated_at: 1.minute.ago)

      expect(described_class.stale_publishing).to contain_exactly(stale)
    end
  end

  it "finds retryable failed messages within the attempt limit" do
    retryable = create(:outbox_message, tenant: tenant, status: "failed", publish_attempts: 1)
    exhausted = create(:outbox_message, tenant: tenant, status: "failed",
                                        publish_attempts: described_class::MAX_PUBLISH_ATTEMPTS)
    permanent = create(:outbox_message, tenant: tenant, status: "failed", permanent_failure: true)

    within_tenant(tenant) do
      [ retryable, exhausted, permanent ].each do |message|
        message.update_columns(updated_at: 10.minutes.ago)
      end

      expect(described_class.retryable_failed).to contain_exactly(retryable)
    end
  end
end
