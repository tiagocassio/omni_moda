# frozen_string_literal: true

require "rails_helper"

RSpec.describe TryOnJob, type: :model do
  let(:tenant) { create(:tenant, slug: "try-on-job-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Prova") }
  let(:variant) { create(:product_variant, tenant: tenant, branch: branch, product: product, sku: "TRY-001") }
  let(:consent) { create(:try_on_consent, tenant: tenant, branch: branch) }

  it "is valid with status, provider, expiry and consistent tenant relations" do
    job = build(:try_on_job, tenant: tenant, branch: branch, try_on_consent: consent, product: product,
                             product_variant: variant)
    within_tenant(tenant, branch: branch) do
      expect(job).to be_valid
      job.save!
      expect(job.status).to eq("queued")
      expect(job.provider).to eq("stub")
      expect(job).not_to be_expired
    end
  end

  it "accepts supported image attachments and rejects unsupported content types" do
    job = create(:try_on_job, tenant: tenant, branch: branch, try_on_consent: consent, product: product,
                              product_variant: variant)

    within_tenant(tenant, branch: branch) do
      job.source_photo.attach(
        io: File.open(Rails.root.join("spec/fixtures/files/sample.png")),
        filename: "sample.png",
        content_type: "image/png"
      )
      job.save!
      expect(job.reload.source_photo).to be_attached
      expect(job).to be_valid
    end

    invalid_job = create(:try_on_job, tenant: tenant, branch: branch, try_on_consent: consent, product: product,
                                      product_variant: variant)
    within_tenant(tenant, branch: branch) do
      invalid_job.source_photo.attach(
        io: StringIO.new("plain text"),
        filename: "sample.txt",
        content_type: "text/plain"
      )
      expect(invalid_job).not_to be_valid
      expect(invalid_job.errors[:source_photo]).to be_present
    end
  end

  it "validates product, variant, consent and conversation ownership" do
    other_tenant = create(:tenant, slug: "try-on-job-other")
    other_branch = within_tenant(other_tenant) { other_tenant.headquarters_branch }
    other_product = create(:product, tenant: other_tenant, name: "Outro Produto")
    other_consent = create(:try_on_consent, tenant: other_tenant, branch: other_branch)

    job = build(:try_on_job, tenant: tenant, branch: branch, try_on_consent: other_consent,
                             product: other_product, product_variant: nil)
    within_tenant(tenant, branch: branch) do
      expect(job).not_to be_valid
      expect(job.errors[:try_on_consent]).to be_present
      expect(job.errors[:product]).to be_present
    end
  end

  it "identifies due jobs for TTL and revoked-consent purge" do
    expired = create(:try_on_job, :expired, tenant: tenant, branch: branch, try_on_consent: consent,
                                              product: product, product_variant: variant)
    active = create(:try_on_job, tenant: tenant, branch: branch, try_on_consent: consent,
                                 product: product, product_variant: variant)
    revoked_consent = create(:try_on_consent, :revoked, tenant: tenant, branch: branch)
    revoked_job = create(:try_on_job, tenant: tenant, branch: branch, try_on_consent: revoked_consent,
                                       product: product, product_variant: variant, expires_at: 1.hour.from_now)

    within_tenant(tenant, branch: branch) do
      expect(TryOnJob.due_for_purge.pluck(:id)).to contain_exactly(expired.id, revoked_job.id)
      expect(TryOnJob.due_for_purge.pluck(:id)).not_to include(active.id)
      expect(expired.expired?).to be(true)
      expect(active.expired?).to be(false)
    end
  end
end
