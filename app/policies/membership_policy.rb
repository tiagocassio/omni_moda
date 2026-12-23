class MembershipPolicy < ApplicationPolicy
  def index?
    owner_of?(tenant)
  end

  def create?
    owner_of?(tenant)
  end

  def update?
    owner_of?(tenant)
  end

  def destroy?
    owner_of?(tenant)
  end

  private

  def tenant
    record.tenant
  end
end
