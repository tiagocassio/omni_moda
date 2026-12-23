class EnableRowLevelSecurityOnMemberships < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      ALTER TABLE memberships ENABLE ROW LEVEL SECURITY;
      ALTER TABLE memberships FORCE ROW LEVEL SECURITY;
      CREATE POLICY tenant_isolation ON memberships
        USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::bigint)
        WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::bigint);
    SQL
  end

  def down
    execute "DROP POLICY IF EXISTS tenant_isolation ON memberships"
    execute "ALTER TABLE memberships NO FORCE ROW LEVEL SECURITY"
    execute "ALTER TABLE memberships DISABLE ROW LEVEL SECURITY"
  end
end
