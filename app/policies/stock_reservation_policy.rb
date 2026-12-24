# frozen_string_literal: true

class StockReservationPolicy < ApplicationPolicy
  def index?
    allowed?(:reservations, :read, tenant: Current.tenant, record: nil)
  end

  def show?
    allowed?(:reservations, :read, tenant: record.tenant, record: record)
  end

  def manage?
    allowed?(:reservations, :manage, tenant: record.tenant, record: record)
  end

  def update?
    manage?
  end

  def cancel?
    manage?
  end

  def destroy?
    manage?
  end
end
