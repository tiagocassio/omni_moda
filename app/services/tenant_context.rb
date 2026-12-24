# Opens a tenant scope for the duration of a block.
#
# Tenants are enforced twice:
#   1. In PostgreSQL, through SET LOCAL app.current_tenant_id inside a transaction,
#      which Row-Level Security policies compare against the tenant_id column.
#   2. In Ruby, through Current.tenant so models and views can read the active tenant.
#
# Outside this block the PostgreSQL setting is unset, so RLS-protected tables
# return no rows and reject writes (fail closed).
module TenantContext
  SETTING_KEY = "app.current_tenant_id"

  module_function

  def with_tenant(tenant)
    tenant_id = tenant.respond_to?(:id) ? tenant.id : tenant
    raise ArgumentError, "a tenant is required to open a tenant context" if tenant_id.blank?

    previous_tenant = Current.tenant
    previous_setting = current_setting
    Current.tenant = tenant if tenant.is_a?(Tenant)

    ApplicationRecord.transaction(requires_new: true) do
      write_setting(tenant_id)

      begin
        yield
      ensure
        begin
          write_setting(previous_setting)
        rescue ActiveRecord::StatementInvalid
          # The block raised inside PostgreSQL (for example an RLS violation),
          # leaving the savepoint aborted. Rolling the savepoint back restores
          # the previous setting without touching the failed transaction.
        end
      end
    end
  ensure
    Current.tenant = previous_tenant
  end

  def current_tenant_id
    current_setting.presence&.to_i
  end

  def current_setting
    # uncached is required: Rails query caching would otherwise return a stale
    # value for current_setting (and skip repeated set_config calls).
    ApplicationRecord.uncached do
      ApplicationRecord.connection.select_value("SELECT current_setting('#{SETTING_KEY}', true)")
    end
  end

  def write_setting(value)
    ApplicationRecord.uncached do
      connection = ApplicationRecord.connection
      connection.select_value(
        "SELECT set_config('#{SETTING_KEY}', #{connection.quote(value.to_s)}, true)"
      )
    end
  end

  # Runs the block inside a savepoint with the tenant RLS setting applied, so
  # commands own their transaction boundary while staying inside the request/
  # job tenant context. Without a tenant it falls back to a plain transaction
  # and RLS fails closed.
  def write_transaction(tenant: Current.tenant, **options, &block)
    tenant_id = tenant.respond_to?(:id) ? tenant.id : tenant
    return ApplicationRecord.transaction(**options, &block) if tenant_id.blank?

    ApplicationRecord.transaction(**{ requires_new: true }.merge(options)) do
      write_setting(tenant_id)
      yield
    end
  end
end
