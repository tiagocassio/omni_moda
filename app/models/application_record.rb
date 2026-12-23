class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # Runs the block scoped to a tenant (see TenantContext). Required around every
  # read or write on tables protected by Row-Level Security.
  def self.with_tenant(tenant, &block)
    TenantContext.with_tenant(tenant, &block)
  end
end
