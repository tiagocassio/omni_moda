# frozen_string_literal: true

module Branches
  module Commands
    class CreateBranch < ApplicationCommand
      Result = Data.define(:success, :branch)

      def initialize(tenant:, attributes:)
        @tenant = tenant
        @attributes = attributes
      end

      def call
        scope = OmniModa::TenantContext.current_or_raise!
        tenant = Current.tenant || Tenant.find(scope.tenant_id)

        branch = nil
        write_transaction do
          branch = tenant.branches.build(@attributes)
          branch.tenant = tenant
          if branch.save
            CommandBus.dispatch(
              RecordDomainEvent,
              event_type: OmniModa::KafkaTopics::BRANCH_CREATED,
              aggregate_type: "Branch",
              aggregate_id: branch.id,
              payload: { name: branch.name, slug: branch.slug, code: branch.code, active: branch.active },
              metadata: { branch_id: branch.id },
              branch_id: branch.id
            )
          end
        end

        Result.new(success: branch.persisted?, branch: branch)
      end
    end
  end
end
