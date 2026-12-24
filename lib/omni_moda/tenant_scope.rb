# frozen_string_literal: true

module OmniModa
  TenantScope = Data.define(:tenant_id) do
    def self.from_tenant(tenant)
      id =
        if tenant.respond_to?(:tenant_id)
          tenant.tenant_id
        elsif tenant.respond_to?(:id)
          tenant.id
        else
          tenant
        end

      new(tenant_id: id)
    end
  end
end
