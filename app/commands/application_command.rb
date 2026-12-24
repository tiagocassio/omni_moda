# frozen_string_literal: true

class ApplicationCommand
  def self.call(**kwargs)
    new(**kwargs).call
  end

  # Runs the write inside a transaction with the tenant RLS write scope applied
  # when a tenant context is active; without one it falls back to a plain AR
  # transaction and RLS fails closed.
  def write_transaction(**options, &block)
    tenant = OmniModa::TenantContext.current
    if tenant
      OmniModa::TenantRls.write_transaction(tenant: tenant, **options, &block)
    else
      ActiveRecord::Base.transaction(**options, &block)
    end
  end
end
