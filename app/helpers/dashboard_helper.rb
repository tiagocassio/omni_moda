module DashboardHelper
  def role_label
    return t("dashboard.show.roles.super_admin") if current_user.super_admin?

    t("dashboard.show.roles.#{current_membership.role.key}", default: current_membership.role.name)
  end
end
