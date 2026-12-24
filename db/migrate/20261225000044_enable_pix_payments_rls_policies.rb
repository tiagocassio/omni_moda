class EnablePixPaymentsRlsPolicies < ActiveRecord::Migration[8.1]
  def up
    OmniModa::TenantRlsPolicies.enable!(:pix_payments, connection: connection)
  end

  def down
    OmniModa::TenantRlsPolicies.disable!(:pix_payments, connection: connection)
  end
end
