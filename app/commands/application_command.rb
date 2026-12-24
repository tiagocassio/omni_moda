# frozen_string_literal: true

class ApplicationCommand
  def self.call(**kwargs)
    new(**kwargs).call
  end

  # Opens a savepoint with the tenant RLS scope applied. Inside a request or
  # tenant job TenantContext is already open, so this is a savepoint that
  # reapplies SET LOCAL app.current_tenant_id; without a current tenant it
  # falls back to a plain transaction and RLS still fails closed.
  def write_transaction(**options, &block)
    TenantContext.write_transaction(tenant: Current.tenant, **options, &block)
  end
end
