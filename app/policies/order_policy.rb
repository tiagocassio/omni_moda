# frozen_string_literal: true

class OrderPolicy < ApplicationPolicy
  def index?
    allowed?(:orders, :read, tenant: Current.tenant, record: nil)
  end

  def show?
    allowed?(:orders, :read, tenant: record.tenant, record: record)
  end

  def manage?
    allowed?(:orders, :manage, tenant: record.tenant, record: record)
  end

  def confirm_payment?
    manage?
  end

  def cancel?
    manage?
  end

  def update?
    manage?
  end

  def destroy?
    manage?
  end
end
