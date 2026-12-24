# frozen_string_literal: true

class ProductPolicy < ApplicationPolicy
  def index?
    allowed?(:products, :read, tenant: Current.tenant, record: nil)
  end

  def create?
    allowed?(:products, :create, tenant: Current.tenant)
  end

  def new?
    create?
  end

  def show?
    allowed?(:products, :read, tenant: record.tenant)
  end

  def update?
    allowed?(:products, :update, tenant: record.tenant)
  end

  def edit?
    update?
  end

  def destroy?
    allowed?(:products, :delete, tenant: record.tenant)
  end
end
