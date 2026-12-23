class DashboardController < ApplicationController
  before_action :require_tenant
  before_action :require_membership

  def show
    authorize current_tenant, :show?
  end
end
