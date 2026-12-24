# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Storefront virtual try-on and LGPD consent", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", name: "Loja Provador") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let!(:product) { create(:product, tenant: tenant, name: "Vestido TryOn", category: "Vestidos") }
  let!(:variant) do
    create(:product_variant, tenant: tenant, branch: branch, product: product, sku: "VEST-900",
                             color: "Preto", size: "M", price_cents: 19_990, stock_total: 3)
  end

  before { host! "example.com" }

  def photo_upload
    fixture_file_upload("spec/fixtures/files/sample.png", "image/png")
  end

  it "renders the LGPD consent disclosure, photo upload and variant selector" do
    get storefront_path("demo")

    expect(response).to have_http_status(:ok)
    body = Nokogiri::HTML(response.body)
    expect(response.body).to include("Provar no corpo", "LGPD", "Autorizo o uso da minha foto")
    expect(body.at_css("form[action='#{storefront_try_on_consents_path("demo")}'] input[type='checkbox']")).to be_present
    expect(body.at_css("form[action='#{storefront_try_ons_path("demo")}'] input[type='file']")).to be_present
    expect(body.at_css("form[action='#{storefront_try_ons_path("demo")}'] select[name='product_variant_id']")).to be_present
  end

  it "grants explicit consent and syncs the storefront session reference" do
    expect do
      post storefront_try_on_consents_path("demo"), params: {
        external_user_id: "visitor-consent",
        consent_version: "2026-01",
        consent: "1"
      }
    end.to change { within_tenant(tenant, branch: branch) { TryOnConsent.count } }.by(1)

    expect(response).to redirect_to(storefront_path("demo"))
    expect(flash[:notice]).to include("Consentimento")
    within_tenant(tenant, branch: branch) do
      consent = TryOnConsent.last
      expect(consent).to be_active
      expect(consent.external_user_id).to eq("visitor-consent")
      expect(consent.consent_version).to eq("2026-01")
      expect(consent.ip_hash).to be_present
      expect(DomainEvent.where(event_type: "try_on.consent_granted").count).to eq(1)
    end

    get storefront_path("demo")
    expect(response.body).to include("Consentimento ativo", "Revogar consentimento")
  end

  it "does not grant consent when the checkbox is not accepted" do
    expect do
      post storefront_try_on_consents_path("demo"), params: { consent: "0", external_user_id: "visitor-no" }
    end.not_to change { within_tenant(tenant, branch: branch) { TryOnConsent.count } }

    expect(response).to redirect_to(storefront_path("demo"))
    expect(flash[:alert]).to include("obrigatório")
  end

  it "fails closed without consent when uploading a photo" do
    expect do
      post storefront_try_ons_path("demo"), params: {
        product_variant_id: variant.id,
        source_photo: photo_upload,
        external_user_id: "visitor-gate"
      }
    end.not_to change { within_tenant(tenant, branch: branch) { TryOnJob.count } }

    expect(response).to redirect_to(storefront_path("demo"))
    expect(flash[:alert]).to include("consent")
    within_tenant(tenant, branch: branch) do
      expect(DomainEvent.where(event_type: "try_on.requested").count).to eq(0)
    end
  end

  it "creates a job after consent, shows the result preview and purges on revocation" do
    post storefront_try_on_consents_path("demo"), params: {
      external_user_id: "visitor-result", consent_version: "1.0", consent: "1"
    }

    expect do
      post storefront_try_ons_path("demo"), params: {
        product_variant_id: variant.id,
        source_photo: photo_upload,
        external_user_id: "visitor-result"
      }
    end.to change { within_tenant(tenant, branch: branch) { TryOnJob.count } }.by(1)

    job = within_tenant(tenant, branch: branch) { TryOnJob.order(:created_at).last }
    expect(response).to redirect_to(storefront_try_on_path("demo", job.id))
    expect(TryOn::ProcessJob).to have_been_enqueued.with(job.id, tenant.id)

    within_tenant(tenant, branch: branch) do
      expect(job.status).to eq("queued")
      expect(job.source_photo).to be_attached
      expect(job.try_on_consent.external_user_id).to eq("visitor-result")
    end

    TryOn::ProcessJob.perform_now(job.id, tenant.id)

    get storefront_try_on_path("demo", job.id)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Sua prova no corpo", "expira em", "Revogar consentimento e apagar fotos")
    expect(response.body).to include("<img")

    post revoke_storefront_try_on_path("demo", job.id)
    expect(response).to redirect_to(storefront_path("demo"))
    expect(flash[:notice]).to include("revogado")
    within_tenant(tenant, branch: branch) do
      job.reload
      expect(job.status).to eq("deleted")
      expect(job.try_on_consent.revoked_at).to be_present
      expect(job.source_photo).not_to be_attached
      expect(job.result_photo).not_to be_attached
      expect(DomainEvent.where(event_type: "try_on.purged").count).to eq(1)
    end
  end

  it "stops accepting new jobs after the consent is revoked" do
    post storefront_try_on_consents_path("demo"), params: { external_user_id: "visitor-stop", consent: "1" }
    post storefront_try_on_consent_revoke_path("demo"), params: { external_user_id: "visitor-stop" }

    expect do
      post storefront_try_ons_path("demo"), params: {
        product_variant_id: variant.id,
        source_photo: photo_upload,
        external_user_id: "visitor-stop"
      }
    end.not_to change { within_tenant(tenant, branch: branch) { TryOnJob.count } }

    expect(response).to redirect_to(storefront_path("demo"))
    expect(flash[:alert]).to include("consent")
  end
end
