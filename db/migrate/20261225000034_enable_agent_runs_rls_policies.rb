class EnableAgentRunsRlsPolicies < ActiveRecord::Migration[8.1]
  def up
    OmniModa::TenantRlsPolicies.enable!(:agent_runs, connection: connection)
  end

  def down
    OmniModa::TenantRlsPolicies.disable!(:agent_runs, connection: connection)
  end
end
