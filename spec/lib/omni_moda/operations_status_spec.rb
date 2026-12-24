# frozen_string_literal: true

require "rails_helper"

RSpec.describe OmniModa::OperationsStatus do
  let(:tenant) { create(:tenant, name: "Operacoes Loja", slug: "ops-status-store") }

  def record_domain_event(event_type: OmniModa::KafkaTopics::PRODUCT_CREATED)
    within_tenant(tenant, scope: "tenant") do
      CommandBus.dispatch(
        RecordDomainEvent,
        event_type: event_type,
        aggregate_type: "Product",
        aggregate_id: SecureRandom.uuid,
        payload: { product_id: SecureRandom.uuid }
      )
      OutboxMessage.order(:created_at).last
    end
  end

  def record_platform_event
    CommandBus.dispatch(
      RecordGlobalPlatformEvent,
      event_type: OmniModa::KafkaTopics::PLATFORM_EVENT,
      aggregate_type: "PlatformEvent",
      aggregate_id: SecureRandom.uuid,
      payload: { source: "operations-status-spec" }
    )
    PlatformOutboxMessage.order(:created_at).last
  end

  it "reports outbox, platform outbox, kafka freshness, recurring jobs and database posture" do
    record_domain_event
    record_platform_event
    KafkaProcessedEvent.create!(
      event_id: SecureRandom.uuid,
      topic: OmniModa::KafkaTopics::DOMAIN_OUTBOX,
      consumer_group: "domain-outbox",
      processed_at: 1.minute.ago
    )
    now = Time.current

    result = described_class.call(now: now)

    expect(result.ok?).to be(true)
    expect(result.status).to eq("ok")
    expect(result.generated_at).to eq(now.iso8601)

    expect(result.outbox[:pending]).to eq(1)
    expect(result.outbox[:total]).to eq(1)
    expect(result.outbox[:stuck]).to eq(0)
    expect(result.outbox[:failed]).to eq(0)
    expect(result.outbox[:oldest_pending_age_seconds]).to be >= 0

    expect(result.platform_outbox[:pending]).to eq(1)
    expect(result.platform_outbox[:failed]).to eq(0)

    expect(result.kafka[:total_processed_events]).to eq(1)
    expect(result.kafka[:fresh]).to be(true)
    expect(result.kafka[:consumer_groups].first[:consumer_group]).to eq("domain-outbox")

    expect(result.recurring[:configured]).to be(true)
    expect(result.recurring[:missing_jobs]).to be_empty
    expect(result.recurring[:jobs].values.filter_map { |job| job[:class] }).to include(
      "PublishOutboxMessagesJob", "Inventory::ExpireReservationsJob", "TryOn::PurgeExpiredJob"
    )

    expect(result.database[:role_safe]).to be(true)
    expect(result.database[:superuser]).to be(false)
    expect(result.database[:bypass_rls]).to be(false)
    expect(result.database[:rls_enforced]).to be(true)
    expect(result.database[:schema_dump_no_comments]).to be(true)
    expect(result.checks.values).to all(be(true))
  end

  it "degrades when tenant and platform outbox messages are stuck or permanently failed" do
    stuck_outbox = record_domain_event
    within_tenant(tenant, scope: "tenant") do
      stuck_outbox.update_columns(status: "publishing", publishing_claimed_at: 2.hours.ago,
                                  updated_at: 2.hours.ago)
    end
    failed_outbox = record_domain_event
    within_tenant(tenant, scope: "tenant") do
      failed_outbox.update_columns(status: "failed", permanent_failure: true, publish_attempts: 10,
                                    last_error: "token=should-not-leak")
    end
    platform_outbox = record_platform_event
    platform_outbox.update_columns(status: "publishing", publishing_claimed_at: 2.hours.ago,
                                   updated_at: 2.hours.ago)

    result = described_class.call

    expect(result.ok?).to be(false)
    expect(result.status).to eq("degraded")
    expect(result.checks[:outbox]).to be(false)
    expect(result.checks[:platform_outbox]).to be(false)
    expect(result.outbox[:pending]).to eq(0)
    expect(result.outbox[:failed]).to eq(1)
    expect(result.outbox[:failed_permanent]).to eq(1)
    expect(result.outbox[:failed_retryable]).to eq(0)
    expect(result.outbox[:stuck]).to eq(1)
    expect(result.platform_outbox[:stuck]).to eq(1)
    expect(JSON.generate(result.to_h)).not_to include("should-not-leak")
    expect(result.to_h).not_to have_key("tenants")
  end

  it "reports stale consumer freshness without exposing processed event payloads" do
    KafkaProcessedEvent.create!(
      event_id: SecureRandom.uuid,
      topic: OmniModa::KafkaTopics::DOMAIN_OUTBOX,
      consumer_group: "domain-outbox",
      processed_at: 3.hours.ago
    )

    result = described_class.call

    expect(result.kafka[:fresh]).to be(false)
    expect(result.kafka[:total_processed_events]).to eq(1)
    expect(result.kafka[:last_processed_at]).to be_present
    expect(result.checks[:kafka]).to be(false)
    expect(result.status).to eq("degraded")
  end

  it "marks recurring jobs missing when the environment schedule lacks a required job" do
    allow(YAML).to receive(:safe_load_file).and_call_original
    allow(YAML).to receive(:safe_load_file)
      .with(Rails.root.join("config/recurring.yml"), aliases: true)
      .and_return({
        "production" => {
          "publish_outbox_messages" => { "class" => "PublishOutboxMessagesJob", "schedule" => "every minute" }
        }
      })

    result = described_class.call

    expect(result.recurring[:configured]).to be(false)
    expect(result.recurring[:missing_jobs]).to contain_exactly(
      "Inventory::ExpireReservationsJob", "TryOn::PurgeExpiredJob"
    )
    expect(result.checks[:recurring]).to be(false)
  end
end
