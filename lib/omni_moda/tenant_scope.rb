# frozen_string_literal: true

module OmniModa
  TenantScope = Data.define(:tenant_id, :branch_ids, :scope) do
    SCOPES = %w[tenant branch].freeze

    def self.from_tenant(tenant, branches: nil, scope: nil)
      id =
        if tenant.respond_to?(:tenant_id)
          tenant.tenant_id
        elsif tenant.respond_to?(:id)
          tenant.id
        else
          tenant
        end

      branch_ids = Array(branches).filter_map { |branch| branch.respond_to?(:id) ? branch.id : branch }
      resolved_scope = scope.presence || (branch_ids.any? ? "branch" : "tenant")
      new(tenant_id: id, branch_ids: branch_ids, scope: resolved_scope)
    end

    def initialize(tenant_id:, branch_ids: [], scope: "tenant")
      normalized_scope = scope.to_s
      raise ArgumentError, "unknown tenant scope: #{scope}" unless SCOPES.include?(normalized_scope)

      normalized_branch_ids = Array(branch_ids).map(&:to_s).reject(&:blank?).uniq.sort
      super(tenant_id: tenant_id.to_s, branch_ids: normalized_branch_ids.freeze, scope: normalized_scope)
    end

    def tenant_wide?
      scope == "tenant"
    end

    def branch_scope?
      scope == "branch"
    end

    def branch_ids_sql
      branch_ids.join(",")
    end
  end
end
