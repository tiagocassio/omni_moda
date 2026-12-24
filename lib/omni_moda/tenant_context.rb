# frozen_string_literal: true

module OmniModa
  class TenantContext
    thread_mattr_accessor :current

    class << self
      def with(tenant, branch: nil, branches: nil, scope: nil, &block)
        resolved_scope = build_scope(tenant, branch: branch, branches: branches, scope: scope)
        previous = current
        previous_tenant = Current.tenant
        previous_branch = Current.branch

        begin
          self.current = resolved_scope
          Current.tenant = tenant if tenant.is_a?(Tenant)
          Current.branch = branch if branch
          TenantScopeConnection.apply!(resolved_scope)
          yield
        ensure
          Current.tenant = previous_tenant
          Current.branch = previous_branch
          self.current = previous
          if previous
            TenantScopeConnection.apply!(previous)
          else
            TenantScopeConnection.clear!
          end
        end
      end

      # Kept as a convenience alias for callers that read as a block helper.
      def with_tenant(tenant, **options, &block)
        with(tenant, **options, &block)
      end

      # Narrows the active request scope after membership/branch resolution.
      # The middleware/request wrapper owns the eventual clear/restore.
      def narrow!(tenant, branch: nil, branches: nil, scope: nil)
        resolved_scope = build_scope(tenant, branch: branch, branches: branches, scope: scope)
        self.current = resolved_scope
        Current.tenant = tenant if tenant.is_a?(Tenant)
        Current.branch = branch if branch
        TenantScopeConnection.apply!(resolved_scope)
        resolved_scope
      end

      def current_or_raise!
        current || raise(OmniModa::Errors::MissingTenantScope, "Tenant scope is required")
      end

      def current_tenant_id
        current&.tenant_id
      end

      def current_branch_ids
        current&.branch_ids || []
      end

      def current_scope
        current&.scope
      end

      def branch_scope?
        current&.branch_scope? || false
      end

      def current_branch_id
        return Current.branch.id if Current.branch
        return unless branch_scope? && current.branch_ids.one?

        current.branch_ids.first
      end

      private

      def build_scope(tenant, branch: nil, branches: nil, scope: nil)
        if tenant.is_a?(TenantScope) && branch.nil? && branches.nil? && scope.nil?
          raise ArgumentError, "a tenant is required to open a tenant context" if tenant.tenant_id.blank?

          return tenant
        end

        resolved_branches = branches || (branch ? [ branch ] : nil)
        resolved_scope = scope.presence || (branch ? "branch" : nil)
        built = TenantScope.from_tenant(tenant, branches: resolved_branches, scope: resolved_scope)
        raise ArgumentError, "a tenant is required to open a tenant context" if built.tenant_id.blank?

        built
      end
    end
  end
end
