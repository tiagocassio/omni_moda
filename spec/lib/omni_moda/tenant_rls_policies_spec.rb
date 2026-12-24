require "rails_helper"

RSpec.describe OmniModa::TenantRlsPolicies do
  let(:connection) { ActiveRecord::Base.connection }
  let(:tenant_tables) { %i[memberships products product_variants social_posts domain_events outbox_messages] }

  it "enables and forces RLS with a tenant_isolation policy on every tenant table" do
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

    policy_rows = connection.select_all(<<~SQL).to_a
      SELECT tablename, policyname, qual, with_check
      FROM pg_policies
      WHERE schemaname = 'public'
        AND tablename IN (#{quoted_tables})
        AND policyname = 'tenant_isolation'
    SQL

    expect(policy_rows.size).to eq(tenant_tables.size)
    policy_rows.each do |row|
      expect(row["qual"]).to include("current_setting('app.current_tenant_id'")
      expect(row["with_check"]).to include("current_setting('app.current_tenant_id'")
    end
  end

  it "generates ENABLE, FORCE, USING and WITH CHECK for a table" do
    sql = described_class.tenant_table_policies_for(:products)

    expect(sql).to include("ALTER TABLE products ENABLE ROW LEVEL SECURITY")
    expect(sql).to include("ALTER TABLE products FORCE ROW LEVEL SECURITY")
    expect(sql).to include("DROP POLICY IF EXISTS tenant_isolation ON products")
    expect(sql).to include("CREATE POLICY tenant_isolation ON products")
    expect(sql).to include("USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::bigint)")
    expect(sql).to include("WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::bigint)")
  end
end
