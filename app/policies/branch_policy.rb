# frozen_string_literal: true

class BranchPolicy < ApplicationPolicy
  def index?
    allowed?(:branches, :read, tenant: Current.tenant, record: nil)
  end

  def show?
    allowed?(:branches, :read, tenant: record.tenant, record: record)
  end

  def create?
    allowed?(:branches, :create, tenant: Current.tenant)
  end

  def update?
    allowed?(:branches, :update, tenant: record.tenant, record: record)
  end

  def destroy?
    allowed?(:branches, :delete, tenant: record.tenant, record: record)
  end
end
