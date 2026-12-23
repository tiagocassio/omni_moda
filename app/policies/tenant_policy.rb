class TenantPolicy < ApplicationPolicy
  def show?
    member_of?(record)
  end

  def update?
    owner_of?(record)
  end

  def destroy?
    owner_of?(record)
  end
end
