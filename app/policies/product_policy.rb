class ProductPolicy < ApplicationPolicy
  # owners, staff and platform super admins manage the catalog of their store.
  def index?
    member_of?(Current.tenant)
  end

  def create?
    member_of?(Current.tenant)
  end

  def new?
    create?
  end

  def show?
    member_of?(record.tenant)
  end

  def update?
    member_of?(record.tenant)
  end

  def edit?
    update?
  end

  def destroy?
    update?
  end
end
