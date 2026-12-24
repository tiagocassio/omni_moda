class EnableTenantRlsPolicies < ActiveRecord::Migration[8.1]
  def up
    OmniModa::TenantRlsPolicies.ensure!(connection: connection)
  end

  def down
    OmniModa::TenantRlsPolicies::TENANT_TABLES.each do |table|
      OmniModa::TenantRlsPolicies.disable!(table, connection: connection)
    end
  end
end
