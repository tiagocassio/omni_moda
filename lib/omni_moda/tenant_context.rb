# frozen_string_literal: true

module OmniModa
  class TenantContext
    thread_mattr_accessor :current

    class << self
      def with(tenant, &block)
        scope = normalize_scope!(tenant)
        previous = current
        previous_tenant = Current.tenant

        begin
          self.current = scope
          Current.tenant = tenant if tenant.is_a?(Tenant)
          TenantScopeConnection.apply!(scope)
          yield
        ensure
          Current.tenant = previous_tenant
          self.current = previous
          if previous
            TenantScopeConnection.apply!(previous)
          else
            TenantScopeConnection.clear!
          end
        end
      end

      # Kept as a convenience alias for callers that read as a block helper.
      def with_tenant(tenant, &block)
        with(tenant, &block)
      end

      def current_or_raise!
        current || raise(OmniModa::Errors::MissingTenantScope, "Tenant scope is required")
      end

      def current_tenant_id
        current&.tenant_id
      end

      private

      def normalize_scope!(tenant)
        scope = tenant.is_a?(TenantScope) ? tenant : TenantScope.from_tenant(tenant)
        raise ArgumentError, "a tenant is required to open a tenant context" if scope.tenant_id.blank?

        scope
      end
    end
  end
end
