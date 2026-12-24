# frozen_string_literal: true

class ApplicationController < ActionController::Base
  include Pundit::Authorization
  include TenantRlsRequestScope

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  around_action :ensure_known_tenant_subdomain
  before_action :set_current_user
  before_action :require_authentication

  after_action :verify_authorized

  rescue_from Pundit::NotAuthorizedError, with: :user_not_authorized
  rescue_from ActiveRecord::RecordNotFound, with: :render_not_found
  rescue_from ActionDispatch::Http::Parameters::ParseError, with: :render_bad_request

  helper_method :current_user, :current_tenant, :current_membership, :current_branch

  private

  # TenantScopeMiddleware opens the tenant context (Current.tenant and the
  # PostgreSQL app.current_tenant_id setting) from the subdomain before the
  # request reaches the controller. Unknown store subdomains render 404; bare
  # domain and reserved platform subdomains (www, app, api) run without tenant.
  def ensure_known_tenant_subdomain
    subdomain = request.subdomain.presence

    if subdomain.present? && !Tenants::Resolver.reserved?(subdomain) && current_tenant.nil?
      return render_not_found
    end

    yield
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

  # Loads Current.membership and narrows the RLS scope to the membership's
  # branch assignments. Platform super admins stay tenant-wide.
  def require_membership
    Current.membership = Current.tenant.memberships.includes(:role).find_by(user: current_user) if current_user
    if Current.membership || current_user&.super_admin?
      apply_membership_branch_scope!
      return
    end

    redirect_to login_path, alert: t("flash.membership_required")
  end

  def apply_membership_branch_scope!
    tenant = Current.tenant
    return if tenant.nil?

    if Current.membership&.branch_scope?
      branches = Current.membership.branches.active.order(is_headquarters: :desc, id: :asc).to_a
      selected = branches.find { |branch| branch.id == session[:branch_id].to_s } if session[:branch_id].present?
      selected ||= branches.first
      OmniModa::TenantContext.narrow!(
        tenant,
        branches: branches.map(&:id),
        branch: selected,
        scope: "branch"
      )
    else
      default_branch = tenant.headquarters_branch
      OmniModa::TenantContext.narrow!(tenant, branch: default_branch, scope: "tenant")
    end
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

  def current_branch
    Current.branch
  end

  def render_not_found
    render "errors/not_found", status: :not_found
  end

  def render_bad_request
    head :bad_request
  end

  def user_not_authorized
    redirect_to root_path, alert: t("flash.not_authorized")
  end
end
