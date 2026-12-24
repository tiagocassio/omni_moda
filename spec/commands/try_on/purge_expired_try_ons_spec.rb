# frozen_string_literal: true

require "rails_helper"

RSpec.describe TryOn::Commands::PurgeExpiredTryOns do
  let(:tenant) { create(:tenant, slug: "try-on-purge-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Limpeza") }
  let(:variant) { create(:product_variant, tenant: tenant, branch: branch, product: product, sku: "PUR-001") }
  let(:consent) { create(:try_on_consent, tenant: tenant, branch: branch, external_user_id: "cliente-purge") }

  def attach_photos(job)
    within_tenant(tenant, branch: branch) do
      job.update!(status: "completed", completed_at: 1.hour.ago) unless job.status == "expired"
      job.source_photo.attach(
        io: File.open(Rails.root.join("spec/fixtures/files/sample.png")),
        filename: "source.png",
        content_type: "image/png"
      )
      job.result_photo.attach(
        io: File.open(Rails.root.join("spec/fixtures/files/sample.png")),
        filename: "result.png",
        content_type: "image/png"
      )
      job.save!
      job
    end
  end

  it "purges expired attachments, marks the job deleted and emits try_on.purged" do
    job = attach_photos(
      create(:try_on_job, :expired, tenant: tenant, branch: branch, try_on_consent: consent,
                                    product: product, product_variant: variant)
    )

    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, tenant: tenant)
    end

    expect(result.success).to be(true)
    expect(result.purged_count).to eq(1)
    expect(result.jobs.map(&:id)).to eq([ job.id ])

    within_tenant(tenant, branch: branch) do
      job.reload
      expect(job.status).to eq("deleted")
      expect(job.deleted_at).to be_present
      expect(job.source_photo).not_to be_attached
      expect(job.result_photo).not_to be_attached
      event = DomainEvent.find_by!(event_type: "try_on.purged")
      expect(event.aggregate_id).to eq(job.id)
      expect(event.payload).to include("try_on_job_id" => job.id, "purge_reason" => "expired")
      outbox = OutboxMessage.find_by!(event_type: "try_on.purged")
      expect(outbox.topic).to eq("try-on-purged")
      expect(outbox.payload["branch_id"]).to eq(branch.id)
    end
  end

  it "purges jobs linked to revoked consents even before expiry" do
    revoked_consent = create(:try_on_consent, :revoked, tenant: tenant, branch: branch,
                                                        external_user_id: "cliente-revogado")
    job = attach_photos(
      create(:try_on_job, tenant: tenant, branch: branch, try_on_consent: revoked_consent,
                          product: product, product_variant: variant, expires_at: 2.hours.from_now)
    )

    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, tenant: tenant)
    end

    expect(result.purged_count).to eq(1)
    within_tenant(tenant, branch: branch) do
      expect(job.reload.status).to eq("deleted")
      expect(job.source_photo).not_to be_attached
      expect(job.result_photo).not_to be_attached
      expect(DomainEvent.find_by(event_type: "try_on.purged").payload["purge_reason"]).to eq("revoked")
    end
  end

  it "does not purge active jobs that are still within retention" do
    job = create(:try_on_job, tenant: tenant, branch: branch, try_on_consent: consent,
                              product: product, product_variant: variant, expires_at: 2.hours.from_now)
    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, tenant: tenant)
    end

    expect(result.purged_count).to eq(0)
    within_tenant(tenant, branch: branch) do
      expect(job.reload.status).to eq("queued")
      expect(DomainEvent.where(event_type: "try_on.purged").count).to eq(0)
    end
  end

  it "supports purging a specific job immediately" do
    job = attach_photos(
      create(:try_on_job, tenant: tenant, branch: branch, try_on_consent: consent,
                          product: product, product_variant: variant, expires_at: 5.hours.from_now)
    )
    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, tenant: tenant, job: job)
    end

    expect(result.success).to be(true)
    expect(result.purged_count).to eq(1)
    within_tenant(tenant, branch: branch) do
      expect(job.reload.status).to eq("deleted")
      expect(job.source_photo).not_to be_attached
      expect(DomainEvent.find_by!(event_type: "try_on.purged").payload["purge_reason"]).to eq("manual")
    end
  end

  it "iterates tenants when no tenant is provided" do
    other_tenant = create(:tenant, slug: "try-on-purge-other")
    other_branch = within_tenant(other_tenant) { other_tenant.headquarters_branch }
    other_product = create(:product, tenant: other_tenant, name: "Outro Vestido")
    other_consent = create(:try_on_consent, tenant: other_tenant, branch: other_branch,
                                            external_user_id: "outro-cliente")
    other_job = create(:try_on_job, :expired, tenant: other_tenant, branch: other_branch,
                                              try_on_consent: other_consent, product: other_product)

    result = described_class.call

    expect(result.success).to be(true)
    expect(result.purged_count).to be >= 1
    within_tenant(other_tenant, branch: other_branch) do
      expect(other_job.reload.status).to eq("deleted")
      expect(other_job.deleted_at).to be_present
    end
  end
end
