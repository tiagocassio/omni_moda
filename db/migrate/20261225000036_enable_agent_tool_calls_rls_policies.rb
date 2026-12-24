class EnableAgentToolCallsRlsPolicies < ActiveRecord::Migration[8.1]
  def up
    OmniModa::TenantRlsPolicies.enable!(:agent_tool_calls, connection: connection)
  end

  def down
    OmniModa::TenantRlsPolicies.disable!(:agent_tool_calls, connection: connection)
  end
end
