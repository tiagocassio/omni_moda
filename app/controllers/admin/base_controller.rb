module Admin
  # All admin pages live on the store subdomain and require a tenant membership
  # (or a platform super admin).
  class BaseController < ApplicationController
    before_action :require_tenant
    before_action :require_membership
  end
end
