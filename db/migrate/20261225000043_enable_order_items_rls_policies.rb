class EnableOrderItemsRlsPolicies < ActiveRecord::Migration[8.1]
  def up
    OmniModa::TenantRlsPolicies.enable!(:order_items, connection: connection)
  end

  def down
    OmniModa::TenantRlsPolicies.disable!(:order_items, connection: connection)
  end
end
