# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Try-on RLS isolation" do
  let(:tenant_a) { create(:tenant, slug: "try-on-rls-a") }
  let(:tenant_b) { create(:tenant, slug: "try-on-rls-b") }
  let!(:hq_a) { within_tenant(tenant_a) { tenant_a.headquarters_branch } }
  let!(:second_a) { create(:branch, tenant: tenant_a, name: "Filial Prova", slug: "filial-prova") }
  let!(:hq_b) { within_tenant(tenant_b) { tenant_b.headquarters_branch } }

  let!(:product_hq_a) { create(:product, tenant: tenant_a, name: "Vestido A") }
  let!(:product_second_a) { create(:product, tenant: tenant_a, name: "Vestido A2") }
  let!(:product_hq_b) { create(:product, tenant: tenant_b, name: "Vestido B") }

  let!(:consent_hq_a) do
    create(:try_on_consent, tenant: tenant_a, branch: hq_a, external_user_id: "cliente-hq-a")
  end
  let!(:consent_second_a) do
    create(:try_on_consent, tenant: tenant_a, branch: second_a, external_user_id: "cliente-second-a")
  end
  let!(:consent_hq_b) do
    create(:try_on_consent, tenant: tenant_b, branch: hq_b, external_user_id: "cliente-hq-b")
  end

  let!(:job_hq_a) do
    create(:try_on_job, tenant: tenant_a, branch: hq_a, try_on_consent: consent_hq_a, product: product_hq_a)
  end
  let!(:job_second_a) do
    create(:try_on_job, tenant: tenant_a, branch: second_a, try_on_consent: consent_second_a,
                        product: product_second_a)
  end
  let!(:job_hq_b) do
    create(:try_on_job, tenant: tenant_b, branch: hq_b, try_on_consent: consent_hq_b, product: product_hq_b)
  end

  before do
    skip "RLS not enforced for superuser" if bypass_rls?
  end

  def bypass_rls?
    ActiveRecord::Base.connection.select_value(
      "SELECT rolsuper OR rolbypassrls FROM pg_roles WHERE rolname = current_user"
    )
  end

  it "fails closed without tenant context" do
    expect(TryOnConsent.count).to eq(0)
    expect(TryOnJob.count).to eq(0)
  end

  it "isolates tenants and branches for consents and jobs" do
    within_tenant(tenant_a, scope: "tenant") do
      expect(TryOnConsent.pluck(:id)).to contain_exactly(consent_hq_a.id, consent_second_a.id)
      expect(TryOnJob.pluck(:id)).to contain_exactly(job_hq_a.id, job_second_a.id)
    end

    OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
      expect(TryOnConsent.pluck(:id)).to eq([ consent_hq_a.id ])
      expect(TryOnJob.pluck(:id)).to eq([ job_hq_a.id ])
    end

    OmniModa::TenantContext.with(tenant_a, branch: second_a) do
      expect(TryOnConsent.pluck(:id)).to eq([ consent_second_a.id ])
      expect(TryOnJob.pluck(:id)).to eq([ job_second_a.id ])
    end

    within_tenant(tenant_b, scope: "tenant") do
      expect(TryOnConsent.pluck(:id)).to eq([ consent_hq_b.id ])
      expect(TryOnJob.pluck(:id)).to eq([ job_hq_b.id ])
    end
  end

  it "rejects cross-tenant and cross-branch inserts" do
    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        TryOnConsent.new(
          tenant: tenant_b, branch: hq_b, channel: "storefront", external_user_id: "x",
          consent_version: "1.0", granted_at: Time.current, metadata: {}
        ).save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)

    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        TryOnConsent.new(
          tenant: tenant_a, branch: second_a, channel: "storefront", external_user_id: "x-branch",
          consent_version: "1.0", granted_at: Time.current, metadata: {}
        ).save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)

    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        TryOnJob.new(
          tenant: tenant_b, branch: hq_b, try_on_consent: consent_hq_b, product: product_hq_b,
          status: "queued", provider: "stub", expires_at: 1.hour.from_now, metadata: {}
        ).save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "cannot update or delete another branch through the active scope" do
    changed = OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
      [
        TryOnConsent.where(id: consent_second_a.id).update_all(revoked_at: Time.current),
        TryOnJob.where(id: job_second_a.id).update_all(status: "deleted", deleted_at: Time.current)
      ]
    end
    expect(changed).to eq([ 0, 0 ])

    within_tenant(tenant_a, scope: "tenant") do
      expect(TryOnConsent.find(consent_second_a.id).revoked_at).to be_nil
      expect(TryOnJob.find(job_second_a.id).status).to eq("queued")
    end
  end

  it "uses uuid casts in the RLS policies" do
    %i[try_on_consents try_on_jobs].each do |table|
      sql = OmniModa::TenantRlsPolicies.tenant_table_policies_for(table)
      expect(sql).to include("::uuid")
      expect(sql).to include("::uuid[]")
      expect(sql).not_to include("::bigint")
    end
  end
end
