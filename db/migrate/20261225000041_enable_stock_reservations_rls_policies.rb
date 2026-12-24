class EnableStockReservationsRlsPolicies < ActiveRecord::Migration[8.1]
  def up
    OmniModa::TenantRlsPolicies.enable!(:stock_reservations, connection: connection)
  end

  def down
    OmniModa::TenantRlsPolicies.disable!(:stock_reservations, connection: connection)
  end
end
