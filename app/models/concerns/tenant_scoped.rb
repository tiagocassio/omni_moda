# Shared behavior for records that belong to a tenant.
#
# Every tenant-owned table carries a tenant_id column protected by a Row-Level
# Security policy, so records can only be read or written inside
# OmniModa::TenantContext.with. This concern fills tenant_id from Current.tenant as
# a convenience and declares the association.
module TenantScoped
  extend ActiveSupport::Concern

  included do
    belongs_to :tenant

    before_validation :assign_current_tenant
    validates :tenant, presence: true
  end

  private

  def assign_current_tenant
    self.tenant ||= Current.tenant
  end
end
