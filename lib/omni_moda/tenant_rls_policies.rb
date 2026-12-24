# frozen_string_literal: true

module OmniModa
  module TenantRlsPolicies
    TENANT_TABLES = %i[
      branches
      roles
      role_permissions
      memberships
      membership_branches
      products
      product_variants
      social_posts
      conversations
      messages
      agent_runs
      agent_tool_calls
      stock_reservations
      orders
      order_items
      pix_payments
      payment_attempts
      try_on_consents
      try_on_jobs
      domain_events
      outbox_messages
    ].freeze

    BRANCH_SCOPED_TABLES = %i[
      branches
      membership_branches
      product_variants
      social_posts
      conversations
      messages
      agent_runs
      agent_tool_calls
      stock_reservations
      orders
      order_items
      pix_payments
      payment_attempts
      try_on_consents
      try_on_jobs
    ].freeze

    module_function

    def ensure!(connection: ActiveRecord::Base.connection)
      tables = (TENANT_TABLES + discovered_tenant_tables(connection)).uniq
      tables.each do |table_name|
        next unless connection.table_exists?(table_name)

        connection.execute policies_for(table_name)
      end
    end

    def enable!(table_name, connection: ActiveRecord::Base.connection)
      connection.execute policies_for(table_name)
    end

    def disable!(table_name, connection: ActiveRecord::Base.connection)
      connection.execute <<~SQL
        DROP POLICY IF EXISTS tenant_isolation ON #{table_name};
        ALTER TABLE #{table_name} NO FORCE ROW LEVEL SECURITY;
        ALTER TABLE #{table_name} DISABLE ROW LEVEL SECURITY;
      SQL
    end

    def tenant_table_policies_for(table_name)
      policies_for(table_name)
    end

    def policies_for(table_name)
      table = table_name.to_sym
      if table == :roles
        roles_policies_for(table)
      elsif table == :role_permissions
        role_permissions_policies_for(table)
      elsif BRANCH_SCOPED_TABLES.include?(table)
        branch_scoped_policies_for(table)
      else
        tenant_policies_for(table)
      end
    end

    def tenant_policies_for(table_name)
      <<~SQL
        ALTER TABLE #{table_name} ENABLE ROW LEVEL SECURITY;
        ALTER TABLE #{table_name} FORCE ROW LEVEL SECURITY;

        DROP POLICY IF EXISTS tenant_isolation ON #{table_name};
        CREATE POLICY tenant_isolation ON #{table_name}
          FOR ALL
          USING (#{tenant_predicate(table_name)})
          WITH CHECK (#{tenant_predicate(table_name)});
      SQL
    end

    def branch_scoped_policies_for(table_name)
      column = table_name.to_sym == :branches ? "id" : "branch_id"
      predicate = <<~SQL.squish
        #{tenant_predicate(table_name)}
        AND (
          current_setting('app.current_scope', true) = 'tenant'
          OR #{table_name}.#{column} = ANY(
            string_to_array(
              NULLIF(current_setting('app.current_branch_ids', true), ''),
              ','
            )::uuid[]
          )
        )
      SQL

      <<~SQL
        ALTER TABLE #{table_name} ENABLE ROW LEVEL SECURITY;
        ALTER TABLE #{table_name} FORCE ROW LEVEL SECURITY;

        DROP POLICY IF EXISTS tenant_isolation ON #{table_name};
        CREATE POLICY tenant_isolation ON #{table_name}
          FOR ALL
          USING (#{predicate})
          WITH CHECK (#{predicate});
      SQL
    end

    def roles_policies_for(table_name)
      predicate = <<~SQL.squish
        #{table_name}.tenant_id IS NULL
        OR #{tenant_predicate(table_name)}
      SQL

      <<~SQL
        ALTER TABLE #{table_name} ENABLE ROW LEVEL SECURITY;
        ALTER TABLE #{table_name} FORCE ROW LEVEL SECURITY;

        DROP POLICY IF EXISTS tenant_isolation ON #{table_name};
        CREATE POLICY tenant_isolation ON #{table_name}
          FOR ALL
          USING (#{predicate})
          WITH CHECK (#{predicate});
      SQL
    end

    def role_permissions_policies_for(table_name)
      predicate = <<~SQL.squish
        EXISTS (
          SELECT 1
          FROM roles
          WHERE roles.id = #{table_name}.role_id
            AND (
              roles.tenant_id IS NULL
              OR roles.tenant_id = #{current_tenant_expression}
            )
        )
      SQL

      <<~SQL
        ALTER TABLE #{table_name} ENABLE ROW LEVEL SECURITY;
        ALTER TABLE #{table_name} FORCE ROW LEVEL SECURITY;

        DROP POLICY IF EXISTS tenant_isolation ON #{table_name};
        CREATE POLICY tenant_isolation ON #{table_name}
          FOR ALL
          USING (#{predicate})
          WITH CHECK (#{predicate});
      SQL
    end

    def tenant_predicate(table_name)
      "#{table_name}.tenant_id = #{current_tenant_expression}"
    end

    def current_tenant_expression
      "NULLIF(current_setting('app.current_tenant_id', true), '')::uuid"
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
