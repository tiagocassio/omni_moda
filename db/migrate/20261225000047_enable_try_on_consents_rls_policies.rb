class EnableTryOnConsentsRlsPolicies < ActiveRecord::Migration[8.1]
  def up
    OmniModa::TenantRlsPolicies.enable!(:try_on_consents)
  end

  def down
    OmniModa::TenantRlsPolicies.disable!(:try_on_consents)
  end
end
