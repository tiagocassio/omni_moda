module TenantHelpers
  # Runs the block with tenant RLS context enabled.
  def within_tenant(tenant, &block)
    OmniModa::TenantContext.with(tenant, &block)
  end

  # Creates a membership for the given tenant. Must run inside the tenant RLS
  # context, which this helper opens for convenience.
  def create_membership(tenant:, user:, role: "staff")
    OmniModa::TenantContext.with(tenant) do
      Membership.create!(tenant: tenant, user: user, role: role)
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
