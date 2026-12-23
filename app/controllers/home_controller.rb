class HomeController < ApplicationController
  skip_before_action :require_authentication, only: :show
  skip_after_action :verify_authorized

  def show
    return if current_tenant.nil?

    if current_user && (current_user.super_admin? || Current.tenant.memberships.exists?(user: current_user))
      redirect_to dashboard_path
    else
      redirect_to login_path
    end
  end
end
