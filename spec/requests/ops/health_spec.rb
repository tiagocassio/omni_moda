# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Ops health endpoint", type: :request do
  around do |example|
    original = ENV["OPS_HEALTH_TOKEN"]
    example.run
  ensure
    original.nil? ? ENV.delete("OPS_HEALTH_TOKEN") : ENV["OPS_HEALTH_TOKEN"] = original
  end

  it "returns operational status without authentication and without secrets or PII" do
    get "/up/ops"

    expect(response).to have_http_status(:ok)
    body = JSON.parse(response.body)
    expect(body["status"]).to eq("ok")
    expect(body.keys).to contain_exactly(
      "status", "generated_at", "database", "outbox", "platform_outbox", "kafka", "recurring", "payments", "checks"
    )
    expect(body["outbox"]).to include("pending", "stuck", "failed", "failed_permanent", "failed_retryable")
    expect(body["platform_outbox"]).to include("pending", "stuck", "failed", "failed_permanent", "failed_retryable")
    expect(body["kafka"]).to include("total_processed_events", "last_processed_at", "fresh", "consumer_groups")
    expect(body["recurring"]).to include("configured", "missing_jobs", "required_jobs")
    expect(body["payments"]).to include("integrations", "providers", "attempts", "healthy", "last_failure_at")
    expect(body["payments"]["attempts"]).to include("failed", "unknown", "unknown_stale", "failover")
    expect(body["database"]).to include("role_safe", "superuser", "bypass_rls", "rls_enforced",
                                        "schema_dump_no_comments")
    expect(response.body).not_to include("password", "token", "secret", "source_photo", "result_photo")
  end

  it "returns 503 when operational checks are degraded" do
    tenant = create(:tenant, slug: "ops-health-degraded")
    within_tenant(tenant, scope: "tenant") do
      CommandBus.dispatch(
        RecordDomainEvent,
        event_type: OmniModa::KafkaTopics::PRODUCT_CREATED,
        aggregate_type: "Product",
        aggregate_id: SecureRandom.uuid,
        payload: { product_id: SecureRandom.uuid }
      )
      OutboxMessage.order(:created_at).last.update_columns(
        status: "failed", permanent_failure: true, publish_attempts: 10
      )
    end

    get "/up/ops"

    expect(response).to have_http_status(:service_unavailable)
    body = JSON.parse(response.body)
    expect(body["status"]).to eq("degraded")
    expect(body["checks"]["outbox"]).to be(false)
    expect(body["outbox"]["failed"]).to eq(1)
  end

  it "returns 503 when a payment attempt is left unknown past the reconciliation window" do
    tenant = create(:tenant, slug: "ops-health-payments")
    branch = within_tenant(tenant) { tenant.headquarters_branch }
    order = within_tenant(tenant, branch: branch, scope: "tenant") { create(:order, tenant: tenant, branch: branch) }
    create(:payment_attempt, :unknown, tenant: tenant, branch: branch, order: order,
           started_at: 2.hours.ago, finished_at: 2.hours.ago)

    get "/up/ops"

    expect(response).to have_http_status(:service_unavailable)
    body = JSON.parse(response.body)
    expect(body["checks"]["payments"]).to be(false)
    expect(body["payments"]["attempts"]["unknown"]).to eq(1)
    expect(body["payments"]["attempts"]["unknown_stale"]).to eq(1)
    expect(response.body).not_to include(tenant.slug, order.code)
  end

  it "requires the configured ops token without leaking it in the response" do
    ENV["OPS_HEALTH_TOKEN"] = "ops-health-secret-token"

    get "/up/ops"
    expect(response).to have_http_status(:unauthorized)
    expect(response.body).not_to include("ops-health-secret-token")

    get "/up/ops", headers: { "X-Ops-Token" => "ops-health-secret-token" }
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("ops-health-secret-token")

    get "/up/ops", headers: { "Authorization" => "Bearer ops-health-secret-token" }
    expect(response).to have_http_status(:ok)
  end
end
