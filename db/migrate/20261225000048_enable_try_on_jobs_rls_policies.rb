class EnableTryOnJobsRlsPolicies < ActiveRecord::Migration[8.1]
  def up
    OmniModa::TenantRlsPolicies.enable!(:try_on_jobs)
  end

  def down
    OmniModa::TenantRlsPolicies.disable!(:try_on_jobs)
  end
end
