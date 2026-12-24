# frozen_string_literal: true

require "rails_helper"

RSpec.describe TryOn::PurgeExpiredJob, type: :job do
  let(:tenant) { create(:tenant, slug: "try-on-purge-job-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Job") }
  let(:consent) { create(:try_on_consent, tenant: tenant, branch: branch) }

  it "runs the purge command and removes expired attachments" do
    job = create(:try_on_job, :expired, tenant: tenant, branch: branch, try_on_consent: consent, product: product)
    within_tenant(tenant, branch: branch) do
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
    end

    expect(described_class.perform_now(tenant.id)).to eq(1)

    within_tenant(tenant, branch: branch) do
      job.reload
      expect(job.status).to eq("deleted")
      expect(job.source_photo).not_to be_attached
      expect(job.result_photo).not_to be_attached
      expect(DomainEvent.find_by!(event_type: "try_on.purged").aggregate_id).to eq(job.id)
    end
  end

  it "is scheduled in recurring tasks" do
    recurring = YAML.load_file(Rails.root.join("config/recurring.yml"))
    expect(recurring.dig("development", "purge_expired_try_ons", "class")).to eq("TryOn::PurgeExpiredJob")
    expect(recurring.dig("production", "purge_expired_try_ons", "class")).to eq("TryOn::PurgeExpiredJob")
  end
end
