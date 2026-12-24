class EnableConversationsRlsPolicies < ActiveRecord::Migration[8.1]
  def up
    OmniModa::TenantRlsPolicies.enable!(:conversations, connection: connection)
  end

  def down
    OmniModa::TenantRlsPolicies.disable!(:conversations, connection: connection)
  end
end
