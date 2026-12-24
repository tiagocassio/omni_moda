# frozen_string_literal: true

# Session SET (apply!) for reads; SET LOCAL (apply_local!) for writes inside AR transactions.
# See TenantRls, TenantContext and config/initializers/tenant_rls_transaction.rb.
module OmniModa
  module TenantScopeConnection
    TENANT_SETTINGS = %w[
      app.current_tenant_id
      app.current_branch_ids
      app.current_scope
    ].freeze

    # Fingerprint of the scope already applied to the raw Postgres connection.
    # A reconnect swaps the backend and drops the SET, while the AR proxy object
    # stays the same; storing it on the raw connection invalidates it naturally.
    FINGERPRINT_IVAR = :@omnimoda_tenant_fingerprint

    module_function

    # Session-level variables for the current connection (web request / job).
    # Pair with clear! when the scope ends so pooled connections do not leak context.
    # Idempotent: requesting the same scope twice is a no-op.
    def apply!(scope)
      connection = ActiveRecord::Base.connection
      fingerprint = fingerprint_for(scope)
      raw = connection.raw_connection
      return if raw.instance_variable_get(FINGERPRINT_IVAR) == fingerprint

      apply_settings(connection, scope, local: false)
      raw.instance_variable_set(FINGERPRINT_IVAR, fingerprint)
    end

    # Transaction-scoped variables for writes inside ActiveRecord transactions.
    def apply_local!(scope)
      apply_settings(ActiveRecord::Base.connection, scope, local: true)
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

    def fingerprint_for(scope)
      [ tenant_id_for(scope).to_s, branch_ids_for(scope), scope_for(scope) ]
    end

    def forget_applied!(connection = ActiveRecord::Base.connection)
      connection.raw_connection.remove_instance_variable(FINGERPRINT_IVAR)
    rescue NameError
      nil
    end

    def tenant_id_for(scope)
      return scope.tenant_id if scope.respond_to?(:tenant_id)

      scope.respond_to?(:id) ? scope.id : scope
    end

    def branch_ids_for(scope)
      return "" unless scope.respond_to?(:branch_ids)

      scope.branch_ids.join(",")
    end

    def scope_for(scope)
      return "tenant" unless scope.respond_to?(:scope)

      scope.scope.to_s
    end

    def apply_settings(connection, scope, local:)
      prefix = local ? "SET LOCAL" : "SET"
      values = {
        "app.current_tenant_id" => tenant_id_for(scope).to_s,
        "app.current_branch_ids" => branch_ids_for(scope),
        "app.current_scope" => scope_for(scope)
      }
      values.each do |setting, value|
        connection.execute("#{prefix} #{setting} = #{connection.quote(value)}")
      end
    end
    private_class_method :apply_settings
  end
end
