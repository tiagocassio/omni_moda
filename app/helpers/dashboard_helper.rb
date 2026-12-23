module DashboardHelper
  def role_label
    return t("dashboard.show.roles.super_admin") if current_user.super_admin?

    t("dashboard.show.roles.#{current_membership.role}")
  end
end
