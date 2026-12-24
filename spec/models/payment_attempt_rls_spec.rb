# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Payment attempt RLS isolation", type: :model do
  before do
    bypasses = ActiveRecord::Base.connection.select_value(
      "SELECT rolbypassrls FROM pg_roles WHERE rolname = current_user"
    )
    skip "DB role bypasses RLS (use omni_moda_app in test, not postgres superuser)" if bypasses == true || bypasses == "t"
  end

  let!(:tenant_a) { create(:tenant, slug: "attempts-a") }
  let!(:tenant_b) { create(:tenant, slug: "attempts-b") }
  let!(:hq_a) { within_tenant(tenant_a) { tenant_a.headquarters_branch } }
  let!(:second_branch_a) { create(:branch, tenant: tenant_a, name: "Filial A2", slug: "attempts-a2") }
  let!(:hq_b) { within_tenant(tenant_b) { tenant_b.headquarters_branch } }
  let!(:integration) { create(:payment_integration, provider: "validapay", active: true) }
  let!(:order_a) { within_tenant(tenant_a, branch: hq_a, scope: "tenant") { create(:order, tenant: tenant_a, branch: hq_a) } }
  let!(:order_a2) do
    within_tenant(tenant_a, branch: second_branch_a, scope: "tenant") do
      create(:order, tenant: tenant_a, branch: second_branch_a)
    end
  end
  let!(:order_b) { within_tenant(tenant_b, branch: hq_b, scope: "tenant") { create(:order, tenant: tenant_b, branch: hq_b) } }
  let!(:attempt_a) do
    create(:payment_attempt, tenant: tenant_a, branch: hq_a, order: order_a, payment_integration: integration,
           provider: "validapay")
  end
  let!(:attempt_a2) do
    create(:payment_attempt, tenant: tenant_a, branch: second_branch_a, order: order_a2,
           payment_integration: integration, provider: "validapay")
  end
  let!(:attempt_b) do
    create(:payment_attempt, tenant: tenant_b, branch: hq_b, order: order_b, payment_integration: integration,
           provider: "validapay")
  end

  it "fails closed without a tenant context and isolates tenants" do
    expect(PaymentAttempt.count).to eq(0)
    within_tenant(tenant_a, scope: "tenant") do
      expect(PaymentAttempt.pluck(:id)).to contain_exactly(attempt_a.id, attempt_a2.id)
      expect(PaymentAttempt.find_by(id: attempt_b.id)).to be_nil
    end
    within_tenant(tenant_b, scope: "tenant") do
      expect(PaymentAttempt.pluck(:id)).to eq([ attempt_b.id ])
    end
  end

  it "restricts branch-scoped reads to allowed branches" do
    OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
      expect(PaymentAttempt.pluck(:id)).to eq([ attempt_a.id ])
      expect(PaymentAttempt.find_by(id: attempt_a2.id)).to be_nil
    end
    OmniModa::TenantContext.with(tenant_a, branches: [ hq_a, second_branch_a ], scope: "branch") do
      expect(PaymentAttempt.pluck(:id)).to contain_exactly(attempt_a.id, attempt_a2.id)
    end
  end

  it "rejects inserts for another tenant or branch and moving rows across tenants" do
    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        attempt = PaymentAttempt.new(
          tenant: tenant_b, branch: hq_a, order: order_b, payment_integration: integration,
          payment_method: "pix", provider: "validapay", started_at: Time.current
        )
        attempt.save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)

    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        attempt = PaymentAttempt.new(
          tenant: tenant_a, branch: second_branch_a, order: order_a2, payment_integration: integration,
          payment_method: "pix", provider: "validapay", started_at: Time.current
        )
        attempt.save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)

    expect do
      OmniModa::TenantContext.with(tenant_a, scope: "tenant") do
        attempt_a.update_column(:tenant_id, tenant_b.id)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end
end
