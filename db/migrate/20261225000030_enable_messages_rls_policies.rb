class EnableMessagesRlsPolicies < ActiveRecord::Migration[8.1]
  def up
    OmniModa::TenantRlsPolicies.enable!(:messages, connection: connection)
  end

  def down
    OmniModa::TenantRlsPolicies.disable!(:messages, connection: connection)
  end
end
