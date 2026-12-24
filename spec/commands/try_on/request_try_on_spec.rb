# frozen_string_literal: true

require "rails_helper"

RSpec.describe TryOn::Commands::RequestTryOn do
  let(:tenant) { create(:tenant, slug: "try-on-request-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Prova") }
  let(:variant) { create(:product_variant, tenant: tenant, branch: branch, product: product, sku: "TRY-001") }
  let(:conversation) { create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511999994444") }
  let(:source_photo) { fixture_file_upload("spec/fixtures/files/sample.png", "image/png") }

  def request_try_on(**overrides)
    within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(
        described_class,
        tenant: tenant,
        branch: branch,
        product: product,
        product_variant: variant,
        source_photo: source_photo,
        channel: "whatsapp",
        external_user_id: "5511999994444",
        **overrides
      )
    end
  end

  it "fails closed without an active LGPD consent" do
    expect do
      result = request_try_on
      expect(result.success).to be(false)
      expect(result.error).to include("consent")
      expect(result.try_on_job).to be_nil
    end.to have_enqueued_job(TryOn::ProcessJob).exactly(0).times

    within_tenant(tenant, branch: branch) do
      expect(TryOnJob.count).to eq(0)
      expect(DomainEvent.where(event_type: "try_on.requested").count).to eq(0)
    end
  end

  it "fails closed when the only consent is revoked or expired" do
    create(:try_on_consent, :revoked, tenant: tenant, branch: branch, channel: "whatsapp",
                                      external_user_id: "5511999994444")
    expired = create(:try_on_consent, :expired, tenant: tenant, branch: branch, channel: "whatsapp",
                                                external_user_id: "5511999994444")

    result = request_try_on

    expect(result.success).to be(false)
    expect(result.error).to include("consent")
    within_tenant(tenant, branch: branch) do
      expect(TryOnJob.count).to eq(0)
      expect(expired).not_to be_active
    end
  end

  it "creates a job with TTL, attaches the source photo, records the event and enqueues processing" do
    create(:try_on_consent, tenant: tenant, branch: branch, channel: "whatsapp",
                            external_user_id: "5511999994444", conversation: conversation)
    job = nil
    freeze_time do
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("TRY_ON_RETENTION_HOURS", 24).and_return("48")

      result = request_try_on(conversation: conversation)

      expect(result.success).to be(true)
      job = result.try_on_job
      expect(job).to be_persisted
      expect(job.status).to eq("queued")
      expect(job.expires_at).to be_within(1.second).of(48.hours.from_now)
      expect(job.conversation_id).to eq(conversation.id)

      within_tenant(tenant, branch: branch) do
        expect(job.reload.source_photo).to be_attached
        event = DomainEvent.find_by!(event_type: "try_on.requested")
        expect(event.aggregate_type).to eq("TryOnJob")
        expect(event.aggregate_id).to eq(job.id)
        expect(event.branch_id).to eq(branch.id)
        expect(event.payload).to include("try_on_job_id" => job.id, "status" => "queued")
        outbox = OutboxMessage.find_by!(event_type: "try_on.requested")
        expect(outbox.topic).to eq("try-on-requested")
      end
    end
    expect(TryOn::ProcessJob).to have_been_enqueued.with(job.id, tenant.id)
  end

  it "rejects a revoked consent even when passed explicitly" do
    consent = create(:try_on_consent, tenant: tenant, branch: branch, channel: "whatsapp",
                                      external_user_id: "5511999994444")
    within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(TryOn::Commands::RevokeConsent, consent: consent, tenant: tenant, branch: branch)
    end
    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, tenant: tenant, branch: branch, product: product,
                                           product_variant: variant, try_on_consent: consent,
                                           channel: "whatsapp", external_user_id: "5511999994444")
    end

    expect(result.success).to be(false)
    within_tenant(tenant, branch: branch) do
      expect(TryOnJob.count).to eq(0)
    end
  end

  it "rejects a product from another tenant" do
    other_tenant = create(:tenant, slug: "try-on-request-other")
    other_product = create(:product, tenant: other_tenant, name: "Produto Alheio")
    result = request_try_on(tenant: tenant, product: other_product, product_variant: nil)

    expect(result.success).to be(false)
    expect(result.error).to include("tenant")
  end
end
