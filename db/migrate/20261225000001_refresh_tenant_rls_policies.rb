class RefreshTenantRlsPolicies < ActiveRecord::Migration[8.1]
  def up
    OmniModa::TenantRlsPolicies.ensure!(connection: connection)
  end

  def down
    OmniModa::TenantRlsPolicies.ensure!(connection: connection)
  end
end
