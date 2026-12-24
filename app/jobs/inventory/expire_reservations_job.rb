# frozen_string_literal: true

module Inventory
  class ExpireReservationsJob < ApplicationJob
    queue_as :default

    def perform(tenant_id = nil)
      tenant = tenant_id.present? ? Tenant.find_by(id: tenant_id) : nil
      result = CommandBus.dispatch(Inventory::Commands::ReleaseExpiredReservations, tenant: tenant)
      result.released_count
    end
  end
end
