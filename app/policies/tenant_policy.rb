# frozen_string_literal: true

class TenantPolicy < ApplicationPolicy
  def show?
    allowed?(:settings, :read, tenant: record, record: nil)
  end

  def update?
    allowed?(:settings, :update, tenant: record, record: nil)
  end

  def destroy?
    allowed?(:settings, :delete, tenant: record, record: nil)
  end
end
