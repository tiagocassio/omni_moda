class ApplicationController < ActionController::Base
  include Pundit::Authorization

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  around_action :with_tenant_context
  before_action :set_current_user
  before_action :require_authentication

  after_action :verify_authorized

  rescue_from Pundit::NotAuthorizedError, with: :user_not_authorized
  rescue_from ActiveRecord::RecordNotFound, with: :render_not_found

  helper_method :current_user, :current_tenant, :current_membership

  private

  # Resolves the store from the subdomain and opens the tenant context (Current
  # and PostgreSQL SET LOCAL app.current_tenant_id) for the whole request.
  # Requests on the bare domain (no subdomain) and on reserved platform
  # subdomains (www, app, api) run without a tenant.
  def with_tenant_context
    subdomain = request.subdomain.presence

    if subdomain.present? && !Tenants::Resolver.reserved?(subdomain)
      tenant = Tenants::Resolver.call(request)
      return render_not_found if tenant.nil?

      TenantContext.with_tenant(tenant) { yield }
    else
      yield
    end
  end

  def set_current_user
    Current.user = User.find_by(id: session[:user_id]) if session[:user_id]
  end

  def require_authentication
    return if current_user

    redirect_to login_path, alert: t("flash.authentication_required")
  end

  def require_tenant
    render_not_found if current_tenant.nil?
  end

  # Loads Current.membership for the signed-in user in the current store.
  # Platform super admins (users.admin) can access any store without a membership.
  def require_membership
    Current.membership = Current.tenant.memberships.find_by(user: current_user) if current_user
    return if Current.membership || current_user&.super_admin?

    redirect_to login_path, alert: t("flash.membership_required")
  end

  def current_user
    Current.user
  end

  def current_tenant
    Current.tenant
  end

  def current_membership
    Current.membership
  end

  def render_not_found
    render "errors/not_found", status: :not_found
  end

  def user_not_authorized
    redirect_to root_path, alert: t("flash.not_authorized")
  end
end
