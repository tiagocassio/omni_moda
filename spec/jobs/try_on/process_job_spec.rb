# frozen_string_literal: true

require "rails_helper"

RSpec.describe TryOn::ProcessJob, type: :job do
  let(:tenant) { create(:tenant, slug: "try-on-process-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Processo") }
  let(:variant) { create(:product_variant, tenant: tenant, branch: branch, product: product, sku: "PRO-001") }
  let(:conversation) { create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511999995555") }
  let(:consent) do
    create(:try_on_consent, tenant: tenant, branch: branch, channel: "whatsapp",
                            external_user_id: "5511999995555", conversation: conversation)
  end

  def create_job(**overrides)
    job = create(:try_on_job, tenant: tenant, branch: branch, try_on_consent: consent, product: product,
                              product_variant: variant, conversation: conversation, **overrides)
    within_tenant(tenant, branch: branch) do
      job.source_photo.attach(
        io: File.open(Rails.root.join("spec/fixtures/files/sample.png")),
        filename: "source.png",
        content_type: "image/png"
      )
      job.save!
    end
    job
  end

  it "generates the result with the deterministic stub, attaches it and delivers to the conversation" do
    job = create_job

    described_class.perform_now(job.id, tenant.id)

    within_tenant(tenant, branch: branch) do
      job.reload
      expect(job.status).to eq("completed")
      expect(job.completed_at).to be_present
      expect(job.external_job_id).to start_with("stub-")
      expect(job.result_photo).to be_attached
      expect(DomainEvent.find_by!(event_type: "try_on.completed").aggregate_id).to eq(job.id)
      message = conversation.messages.outbound.find_by("metadata ? 'try_on_job_id'")
      expect(message).to be_present
      expect(message.media_url).to be_present
      expect(message.content).to include("Vestido Processo")
    end
  end

  it "stops without generating a result when consent was revoked" do
    job = create_job
    within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(TryOn::Commands::RevokeConsent, consent: consent, tenant: tenant, branch: branch,
                                                          conversation: conversation)
    end

    described_class.perform_now(job.id, tenant.id)

    within_tenant(tenant, branch: branch) do
      job.reload
      expect(job.status).to eq("failed")
      expect(job.result_photo).not_to be_attached
      expect(job.error_message).to include("consent")
      expect(DomainEvent.where(event_type: "try_on.completed").count).to eq(0)
      expect(DomainEvent.find_by!(event_type: "try_on.failed").aggregate_id).to eq(job.id)
    end
  end

  it "marks the job failed cleanly when the provider returns an error" do
    job = create_job
    failed_result = TryOn::ProviderClient::Result.new(
      success: false, provider: "stub", image_data: nil, content_type: nil,
      external_job_id: nil, raw_payload: nil, error: "provider exploded"
    )
    allow(TryOn::ProviderClient).to receive(:for).and_return(double(generate: failed_result))

    described_class.perform_now(job.id, tenant.id)

    within_tenant(tenant, branch: branch) do
      job.reload
      expect(job.status).to eq("failed")
      expect(job.error_message).to include("provider exploded")
      expect(job.result_photo).not_to be_attached
      expect(DomainEvent.find_by!(event_type: "try_on.failed").aggregate_id).to eq(job.id)
    end
  end

  it "does nothing for a deleted job" do
    job = create_job(deleted_at: nil)
    within_tenant(tenant, branch: branch) do
      job.update!(status: "deleted", deleted_at: Time.current)
    end

    described_class.perform_now(job.id, tenant.id)

    within_tenant(tenant, branch: branch) do
      expect(job.reload.status).to eq("deleted")
      expect(DomainEvent.where(event_type: "try_on.completed").count).to eq(0)
    end
  end
end
