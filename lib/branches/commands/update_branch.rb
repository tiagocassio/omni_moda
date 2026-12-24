# frozen_string_literal: true

module Branches
  module Commands
    class UpdateBranch < ApplicationCommand
      Result = Data.define(:success, :branch)

      def initialize(branch:, attributes:, tenant:)
        @branch = branch
        @attributes = attributes
        @tenant = tenant
      end

      def call
        OmniModa::TenantContext.current_or_raise!
        branch = @tenant.branches.find(@branch.id)

        write_transaction do
          if branch.update(@attributes)
            CommandBus.dispatch(
              RecordDomainEvent,
              event_type: OmniModa::KafkaTopics::BRANCH_UPDATED,
              aggregate_type: "Branch",
              aggregate_id: branch.id,
              payload: { name: branch.name, slug: branch.slug, code: branch.code, active: branch.active },
              metadata: { branch_id: branch.id },
              branch_id: branch.id
            )
          end
        end

        Result.new(success: branch.errors.empty?, branch: branch)
      end
    end
  end
end
