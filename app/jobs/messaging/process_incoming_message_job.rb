# frozen_string_literal: true

module Messaging
  class ProcessIncomingMessageJob < ApplicationJob
    queue_as :default

    def perform(tenant_id:, branch_id:, channel:, payload:, driver: nil)
      tenant = Tenant.find_by(id: tenant_id)
      return if tenant.nil?

      branch = resolve_branch(tenant, branch_id)
      return if branch.nil?

      OmniModa::TenantContext.with(tenant, branch: branch, scope: "branch") do
        adapter = Messaging::AdapterFactory.for(tenant: tenant, branch: branch, channel: channel, driver: driver)
        Array(adapter.parse_webhook(payload)).each do |inbound|
          CommandBus.dispatch(
            Messaging::Commands::ReceiveInboundMessage,
            tenant: tenant,
            branch: branch,
            inbound: inbound
          )
        end
      end
    end

    private

    def resolve_branch(tenant, branch_id)
      OmniModa::TenantContext.with(tenant) do
        branch_id.present? ? tenant.branches.find_by(id: branch_id) : tenant.headquarters_branch
      end
    end
  end
end
