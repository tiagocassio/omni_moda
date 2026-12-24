# frozen_string_literal: true

module TenantHelpers
  ROLE_ALIASES = {
    "owner" => "tenant_owner",
    "staff" => "branch_manager"
  }.freeze

  # Runs the block with tenant (and optional branch) RLS context enabled.
  def within_tenant(tenant, **scope_options, &block)
    OmniModa::TenantContext.with(tenant, **scope_options, &block)
  end

  def system_roles
    RbacSeeder.seed_system!
  end

  def system_role(key)
    system_roles.fetch(key.to_s)
  end

  # Creates a membership for the given tenant. Must run inside the tenant RLS
  # context, which this helper opens for convenience.
  def create_membership(tenant:, user:, role: "branch_manager", branches: nil)
    role_key = ROLE_ALIASES.fetch(role.to_s, role.to_s)
    role_record = system_role(role_key)

    OmniModa::TenantContext.with(tenant) do
      membership = Membership.create!(tenant: tenant, user: user, role: role_record)
      assigned = branches.presence || (role_record.scope_type == "branch" ? [ tenant.headquarters_branch ] : [])
      Array(assigned).compact.each do |branch|
        MembershipBranch.create!(tenant: tenant, membership: membership, branch: branch)
      end
      membership
    end
  end

  def membership_for(tenant:, user:)
    OmniModa::TenantContext.with(tenant) do
      Membership.find_by(tenant: tenant, user: user)
    end
  end
end

RSpec.configure do |config|
  config.include TenantHelpers
end
