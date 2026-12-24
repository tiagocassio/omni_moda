# frozen_string_literal: true

module OmniModa
  module TenantRlsPolicies
    TENANT_TABLES = %i[
      memberships
      products
      product_variants
      social_posts
      domain_events
      outbox_messages
    ].freeze

    module_function

    def ensure!(connection: ActiveRecord::Base.connection)
      tables = (TENANT_TABLES + discovered_tenant_tables(connection)).uniq
      tables.each do |table_name|
        next unless connection.table_exists?(table_name)

        connection.execute tenant_table_policies_for(table_name)
      end
    end

    def enable!(table_name, connection: ActiveRecord::Base.connection)
      connection.execute tenant_table_policies_for(table_name)
    end

    def disable!(table_name, connection: ActiveRecord::Base.connection)
      connection.execute <<~SQL
        DROP POLICY IF EXISTS tenant_isolation ON #{table_name};
        ALTER TABLE #{table_name} NO FORCE ROW LEVEL SECURITY;
        ALTER TABLE #{table_name} DISABLE ROW LEVEL SECURITY;
      SQL
    end

    def tenant_table_policies_for(table_name)
      <<~SQL
        ALTER TABLE #{table_name} ENABLE ROW LEVEL SECURITY;
        ALTER TABLE #{table_name} FORCE ROW LEVEL SECURITY;

        DROP POLICY IF EXISTS tenant_isolation ON #{table_name};
        CREATE POLICY tenant_isolation ON #{table_name}
          FOR ALL
          USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::bigint)
          WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::bigint);
      SQL
    end

    def discovered_tenant_tables(connection)
      connection.tables.filter_map do |table_name|
        table = table_name.to_s
        next if table == "tenants"

        table.to_sym if connection.column_exists?(table, :tenant_id)
      end
    end
  end
end
