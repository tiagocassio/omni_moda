class EnableOrdersRlsPolicies < ActiveRecord::Migration[8.1]
  def up
    OmniModa::TenantRlsPolicies.enable!(:orders, connection: connection)
  end

  def down
    OmniModa::TenantRlsPolicies.disable!(:orders, connection: connection)
  end
end
