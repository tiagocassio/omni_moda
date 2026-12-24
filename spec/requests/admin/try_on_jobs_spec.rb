# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin try-on jobs", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", name: "Loja Provador") }
  let!(:hq) { within_tenant(tenant) { tenant.headquarters_branch } }
  let!(:second_branch) { create(:branch, tenant: tenant, name: "Filial Provador", slug: "filial-provador") }
  let(:owner) { create(:user, email: "owner@example.com", password: "password123", name: "Owner") }
  let(:staff) { create(:user, email: "staff@example.com", password: "password123", name: "Staff") }
  let(:sales) { create(:user, email: "sales@example.com", password: "password123", name: "Sales") }
  let(:outsider) { create(:user, email: "outsider@example.com", password: "password123", name: "Outsider") }

  let!(:product) { create(:product, tenant: tenant, name: "Vestido Provador") }
  let!(:second_product) { create(:product, tenant: tenant, name: "Saia Provador") }
  let!(:variant) { create(:product_variant, tenant: tenant, branch: hq, product: product, sku: "TRY-100") }
  let!(:second_variant) do
    create(:product_variant, tenant: tenant, branch: second_branch, product: second_product, sku: "TRY-200")
  end
  let!(:consent_hq) { create(:try_on_consent, tenant: tenant, branch: hq, external_user_id: "cliente-hq") }
  let!(:consent_second) { create(:try_on_consent, tenant: tenant, branch: second_branch, external_user_id: "cliente-sul") }
  let!(:job_hq) do
    create(:try_on_job, tenant: tenant, branch: hq, try_on_consent: consent_hq, product: product,
                        product_variant: variant, status: "queued")
  end
  let!(:job_second) do
    create(:try_on_job, :failed, tenant: tenant, branch: second_branch, try_on_consent: consent_second,
                                 product: second_product, product_variant: second_variant, error_message: "falhou")
  end

  before do
    host! "demo.example.com"
    create_membership(tenant: tenant, user: owner, role: "owner")
    create_membership(tenant: tenant, user: staff, role: "staff")
    create_membership(tenant: tenant, user: sales, role: "sales_attendant")
    create_membership(tenant: create(:tenant, slug: "other"), user: outsider, role: "owner")
  end

  def sign_in(user, password: "password123")
    post session_path, params: { email: user.email, password: password }
  end

  it "redirects guests and users from another store to login" do
    get admin_try_on_jobs_path
    expect(response).to redirect_to(login_path)

    sign_in(outsider)
    get admin_try_on_jobs_path
    expect(response).to redirect_to(login_path)
  end

  it "lists try-on jobs with LGPD consent indicators and filters" do
    sign_in(owner)

    get admin_try_on_jobs_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Vestido Provador", "Saia Provador", "TRY-100", "TRY-200",
                                     "Consentimento LGPD", "Ativo")

    get admin_try_on_jobs_path, params: { status: "failed" }
    expect(response.body).to include("Saia Provador")
    expect(response.body).not_to include("Vestido Provador")

    get admin_try_on_jobs_path, params: { branch_id: second_branch.id }
    expect(response.body).to include("Saia Provador")
    expect(response.body).not_to include("Vestido Provador")

    get admin_try_on_jobs_path, params: { q: "cliente-sul" }
    expect(response.body).to include("Saia Provador")
    expect(response.body).not_to include("Vestido Provador")
  end

  it "allows branch managers and sales attendants to read jobs" do
    sign_in(staff)
    get admin_try_on_jobs_path
    expect(response).to have_http_status(:ok)

    sign_in(sales)
    get admin_try_on_jobs_path
    expect(response).to have_http_status(:ok)
  end

  it "respects branch-scoped memberships" do
    branch_staff = create(:user, email: "branch@example.com", password: "password123", name: "Branch")
    create_membership(tenant: tenant, user: branch_staff, role: "branch_manager", branches: [ hq ])
    sign_in(branch_staff)

    get admin_try_on_jobs_path, params: { branch_id: second_branch.id }
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Saia Provador")
  end

  it "shows job details, consent trail and LGPD actions" do
    sign_in(owner)

    get admin_try_on_job_path(job_hq)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Vestido Provador", "TRY-100", "cliente-hq", "1.0",
                                     "Revogar consentimento", "Remover fotos", "Consentimento LGPD")
  end

  it "revokes consent through the command bus" do
    sign_in(owner)

    patch revoke_admin_try_on_job_path(job_hq)

    expect(response).to redirect_to(admin_try_on_job_path(job_hq))
    expect(flash[:notice]).to include("revogado")
    within_tenant(tenant, branch: hq) do
      expect(consent_hq.reload.revoked_at).to be_present
      expect(DomainEvent.where(event_type: "try_on.consent_revoked").count).to eq(1)
    end
  end

  it "purges attachments through the command bus" do
    within_tenant(tenant, branch: hq) do
      job_hq.source_photo.attach(
        io: File.open(Rails.root.join("spec/fixtures/files/sample.png")),
        filename: "source.png", content_type: "image/png"
      )
      job_hq.result_photo.attach(
        io: File.open(Rails.root.join("spec/fixtures/files/sample.png")),
        filename: "result.png", content_type: "image/png"
      )
      job_hq.save!
    end
    sign_in(owner)

    patch purge_admin_try_on_job_path(job_hq)

    expect(response).to redirect_to(admin_try_on_job_path(job_hq))
    expect(flash[:notice]).to include("removidas")
    within_tenant(tenant, branch: hq) do
      expect(job_hq.reload.status).to eq("deleted")
      expect(job_hq.source_photo).not_to be_attached
      expect(job_hq.result_photo).not_to be_attached
      expect(DomainEvent.where(event_type: "try_on.purged").count).to eq(1)
    end
  end

  it "denies management actions to a sales attendant" do
    sign_in(sales)

    patch revoke_admin_try_on_job_path(job_hq)

    expect(response).to redirect_to(root_path)
    within_tenant(tenant, branch: hq) do
      expect(consent_hq.reload.revoked_at).to be_nil
    end
  end

  it "returns 404 for a job from another tenant" do
    other_tenant = create(:tenant, slug: "another-try-on")
    other_branch = within_tenant(other_tenant) { other_tenant.headquarters_branch }
    other_product = create(:product, tenant: other_tenant, name: "Outro Produto")
    other_consent = create(:try_on_consent, tenant: other_tenant, branch: other_branch)
    other_job = create(:try_on_job, tenant: other_tenant, branch: other_branch, try_on_consent: other_consent,
                                    product: other_product)
    sign_in(owner)

    get admin_try_on_job_path(other_job)
    expect(response).to have_http_status(:not_found)
  end
end
