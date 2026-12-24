# frozen_string_literal: true

module Memberships
  module Commands
    class AssignRole < ApplicationCommand
      Result = Data.define(:success, :membership)

      def initialize(membership:, role:, branch_ids: nil)
        @membership = membership
        @role = role
        @branch_ids = branch_ids
      end

      def call
        scope = OmniModa::TenantContext.current_or_raise!
        tenant = Current.tenant || Tenant.find(scope.tenant_id)
        membership = tenant.memberships.find(@membership.id)
        role = Role.where("tenant_id IS NULL OR tenant_id = ?", tenant.id).find(@role.id)
        branch_ids = normalize_branch_ids(tenant, membership, role)

        write_transaction do
          membership.update!(role: role)
          replace_branch_assignments!(membership, branch_ids) unless branch_ids.nil?
          CommandBus.dispatch(
            RecordDomainEvent,
            event_type: OmniModa::KafkaTopics::MEMBERSHIP_ROLE_ASSIGNED,
            aggregate_type: "Membership",
            aggregate_id: membership.id,
            payload: {
              user_id: membership.user_id,
              role_id: role.id,
              role_key: role.key,
              branch_ids: membership.assigned_branch_ids
            },
            metadata: { role_key: role.key },
            branch_id: OmniModa::TenantContext.current_branch_id
          )
        end

        Result.new(success: true, membership: membership)
      rescue ActiveRecord::RecordNotFound, ActiveRecord::RecordInvalid => e
        membership&.errors&.add(:base, e.message) if membership
        Result.new(success: false, membership: membership || @membership)
      end

      private

      def normalize_branch_ids(tenant, membership, role)
        return nil if @branch_ids.nil?

        ids = Array(@branch_ids).map(&:to_s).reject(&:blank?).uniq
        if ids.empty?
          return [] if role.scope_type == "tenant"

          raise ActiveRecord::RecordInvalid.new(membership), "branch role requires at least one branch"
        end

        allowed = tenant.branches.where(id: ids).pluck(:id)
        raise ActiveRecord::RecordInvalid.new(membership), "branch does not belong to tenant" if allowed.size != ids.size

        allowed
      end

      def replace_branch_assignments!(membership, branch_ids)
        membership.membership_branches.destroy_all
        branch_ids.each do |branch_id|
          membership.membership_branches.create!(tenant_id: membership.tenant_id, branch_id: branch_id)
        end
      end
    end
  end
end
