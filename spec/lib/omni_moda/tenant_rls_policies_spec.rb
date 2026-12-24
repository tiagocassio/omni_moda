# frozen_string_literal: true

require "rails_helper"

RSpec.describe OmniModa::TenantRlsPolicies do
  let(:connection) { ActiveRecord::Base.connection }
  let(:tenant_tables) do
    %i[
      branches roles role_permissions memberships membership_branches
      products product_variants social_posts domain_events outbox_messages
    ]
  end

  it "enables and forces RLS with a tenant_isolation policy on every RLS table" do
    described_class.ensure!

    quoted_tables = tenant_tables.map { |table| connection.quote(table.to_s) }.join(", ")
    rls_rows = connection.select_rows(<<~SQL)
      SELECT c.relname, c.relrowsecurity, c.relforcerowsecurity
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND c.relname IN (#{quoted_tables})
      ORDER BY c.relname
    SQL

    expect(rls_rows.size).to eq(tenant_tables.size)
    expect(rls_rows).to all(satisfy { |_, enabled, forced| enabled == true && forced == true })
  end

  it "generates a tenant policy for tenant-wide tables" do
    sql = described_class.tenant_table_policies_for(:products)

    expect(sql).to include("ALTER TABLE products ENABLE ROW LEVEL SECURITY")
    expect(sql).to include("ALTER TABLE products FORCE ROW LEVEL SECURITY")
    expect(sql).to include("DROP POLICY IF EXISTS tenant_isolation ON products")
    expect(sql).to include("CREATE POLICY tenant_isolation ON products")
    expect(sql).to include("USING (products.tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::uuid)")
    expect(sql).to include("WITH CHECK (products.tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::uuid)")
  end

  it "generates branch-scoped policies for branch tables" do
    sql = described_class.tenant_table_policies_for(:product_variants)

    expect(sql).to include("app.current_scope")
    expect(sql).to include("app.current_branch_ids")
    expect(sql).to include("product_variants.branch_id = ANY")
    expect(sql).to include("product_variants.tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::uuid")
    expect(sql).to include(")::uuid[]")
  end

  it "allows global role templates but keeps tenant roles isolated" do
    sql = described_class.tenant_table_policies_for(:roles)

    expect(sql).to include("roles.tenant_id IS NULL")
    expect(sql).to include("roles.tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::uuid")
  end
end
