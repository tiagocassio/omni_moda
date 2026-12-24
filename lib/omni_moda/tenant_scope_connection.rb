# frozen_string_literal: true

# Session SET (apply!) for reads; SET LOCAL (apply_local!) for writes inside AR transactions.
# See TenantRls, TenantContext and config/initializers/tenant_rls_transaction.rb.
module OmniModa
  module TenantScopeConnection
    TENANT_SETTINGS = %w[
      app.current_tenant_id
    ].freeze

    # Fingerprint of the tenant already applied to the raw Postgres connection.
    # A reconnect swaps the backend and drops the SET, while the AR proxy object
    # stays the same; storing it on the raw connection invalidates it naturally.
    FINGERPRINT_IVAR = :@omnimoda_tenant_fingerprint

    module_function

    # Session-level variables for the current connection (web request / job).
    # Pair with clear! when the scope ends so pooled connections do not leak context.
    # Idempotent: requesting the same tenant twice is a no-op.
    def apply!(tenant)
      connection = ActiveRecord::Base.connection
      fingerprint = fingerprint_for(tenant)
      raw = connection.raw_connection
      return if raw.instance_variable_get(FINGERPRINT_IVAR) == fingerprint

      connection.execute("SET app.current_tenant_id = #{connection.quote(tenant_id_for(tenant).to_s)}")
      raw.instance_variable_set(FINGERPRINT_IVAR, fingerprint)
    end

    # Transaction-scoped variables for writes inside ActiveRecord transactions.
    def apply_local!(tenant)
      connection = ActiveRecord::Base.connection
      connection.execute("SET LOCAL app.current_tenant_id = #{connection.quote(tenant_id_for(tenant).to_s)}")
    end

    def clear!
      connection = ActiveRecord::Base.connection
      TENANT_SETTINGS.each do |setting|
        connection.execute("RESET #{setting}")
      rescue ActiveRecord::StatementInvalid
        nil
      end
      forget_applied!(connection)
    end

    def fingerprint_for(tenant)
      [ tenant_id_for(tenant).to_s ]
    end

    def forget_applied!(connection = ActiveRecord::Base.connection)
      connection.raw_connection.remove_instance_variable(FINGERPRINT_IVAR)
    rescue NameError
      nil
    end

    def tenant_id_for(tenant)
      return tenant.tenant_id if tenant.respond_to?(:tenant_id)

      tenant.respond_to?(:id) ? tenant.id : tenant
    end
  end
end
