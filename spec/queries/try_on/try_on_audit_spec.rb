# frozen_string_literal: true

require "rails_helper"

RSpec.describe TryOn::Queries::TryOnAudit do
  let(:tenant) { create(:tenant, slug: "try-on-audit-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:second_branch) { create(:branch, tenant: tenant, name: "Filial Auditoria", slug: "filial-auditoria") }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Auditado") }
  let(:consent) { create(:try_on_consent, tenant: tenant, branch: branch, external_user_id: "cliente-auditoria") }
  let!(:queued_job) do
    create(:try_on_job, tenant: tenant, branch: branch, try_on_consent: consent, product: product)
  end
  let!(:completed_job) do
    create(:try_on_job, :completed, tenant: tenant, branch: branch, try_on_consent: consent, product: product)
  end
  let!(:deleted_job) do
    create(:try_on_job, :deleted, tenant: tenant, branch: branch, try_on_consent: consent, product: product)
  end

  def ask(params = {})
    QueryBus.ask(described_class, scope: Current.tenant.try_on_jobs, tenant: Current.tenant, params: params)
  end

  it "returns hydrated jobs and status counts without loading image binaries" do
    result = within_tenant(tenant, branch: branch) { ask }

    expect(result.jobs.map(&:id)).to contain_exactly(queued_job.id, completed_job.id, deleted_job.id)
    expect(result.counts).to eq("queued" => 1, "completed" => 1, "deleted" => 1)
    expect(result.jobs.first).to be_a(TryOnJob)
    expect(result.jobs.first.association(:product)).to be_loaded
  end

  it "filters by status, branch and search text" do
    within_tenant(tenant, branch: branch) do
      expect(ask(status: "completed").jobs.map(&:id)).to eq([ completed_job.id ])
      expect(ask(q: "Auditado").jobs.size).to eq(3)
      expect(ask(q: "não existe").jobs).to be_empty
    end

    other_job = create(:try_on_job, tenant: tenant, branch: second_branch, product: product,
                                    try_on_consent: create(:try_on_consent, tenant: tenant, branch: second_branch))
    within_tenant(tenant, scope: "tenant") do
      result = QueryBus.ask(described_class, scope: Current.tenant.try_on_jobs, tenant: tenant,
                                             params: { branch_id: second_branch.id })
      expect(result.jobs.map(&:id)).to eq([ other_job.id ])
      expect(result.counts).to eq("queued" => 1)
    end
  end

  it "isolates tenants and fails closed without tenant context" do
    other_tenant = create(:tenant, slug: "try-on-audit-other")
    other_branch = within_tenant(other_tenant) { other_tenant.headquarters_branch }
    other_product = create(:product, tenant: other_tenant, name: "Vestido Alheio")
    other_consent = create(:try_on_consent, tenant: other_tenant, branch: other_branch)
    other_job = create(:try_on_job, tenant: other_tenant, branch: other_branch,
                                    try_on_consent: other_consent, product: other_product)

    within_tenant(tenant, branch: branch) do
      expect(ask.jobs.map(&:id)).not_to include(other_job.id)
    end
    expect(described_class.call(scope: tenant.try_on_jobs, tenant: tenant, params: {}).jobs).to be_empty
  end
end
