class SessionsController < ApplicationController
  skip_before_action :require_authentication, only: %i[new create]
  skip_after_action :verify_authorized
  before_action :require_tenant

  def new
    return unless current_user && Current.tenant.memberships.exists?(user: current_user)

    redirect_to dashboard_path
  end

  def create
    user = User.authenticate_by(email: params[:email].to_s.strip.downcase, password: params[:password].to_s)
    membership = Current.tenant.memberships.find_by(user: user) if user

    if user && (membership || user.super_admin?)
      reset_session
      session[:user_id] = user.id
      Current.user = user
      Current.membership = membership
      redirect_to dashboard_path, notice: t("flash.signed_in")
    else
      flash.now[:alert] = t("flash.invalid_credentials")
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    reset_session
    Current.reset
    redirect_to login_path, notice: t("flash.signed_out")
  end
end
