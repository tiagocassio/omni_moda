# frozen_string_literal: true

class MembershipPolicy < ApplicationPolicy
  def index?
    allowed?(:memberships, :read, tenant: tenant, record: nil)
  end

  def create?
    allowed?(:memberships, :create, tenant: tenant, record: nil)
  end

  def update?
    allowed?(:memberships, :update, tenant: tenant, record: record)
  end

  def destroy?
    allowed?(:memberships, :delete, tenant: tenant, record: record)
  end

  private

  def tenant
    record.tenant
  end
end
