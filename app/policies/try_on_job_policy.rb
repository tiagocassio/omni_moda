# frozen_string_literal: true

class TryOnJobPolicy < ApplicationPolicy
  def index?
    allowed?(:try_on, :read, tenant: Current.tenant, record: nil)
  end

  def show?
    allowed?(:try_on, :read, tenant: record.tenant, record: record)
  end

  def manage?
    allowed?(:try_on, :manage, tenant: record.tenant, record: record)
  end

  def revoke?
    manage?
  end

  def purge?
    manage?
  end

  def update?
    manage?
  end

  def destroy?
    manage?
  end
end
