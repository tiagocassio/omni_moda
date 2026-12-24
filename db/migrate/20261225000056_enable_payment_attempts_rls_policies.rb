# frozen_string_literal: true

class EnablePaymentAttemptsRlsPolicies < ActiveRecord::Migration[8.1]
  def up
    OmniModa::TenantRlsPolicies.enable!(:payment_attempts, connection: connection)
  end

  def down
    OmniModa::TenantRlsPolicies.disable!(:payment_attempts, connection: connection)
  end
end
