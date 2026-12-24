# frozen_string_literal: true

module TryOn
  class PurgeExpiredJob < ApplicationJob
    queue_as :default

    def perform(tenant_id = nil)
      tenant = tenant_id.present? ? Tenant.find_by(id: tenant_id) : nil
      result = CommandBus.dispatch(TryOn::Commands::PurgeExpiredTryOns, tenant: tenant)
      result.purged_count
    end
  end
end
