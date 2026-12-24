class SocialPostPolicy < ApplicationPolicy
  def index?
    member_of?(Current.tenant)
  end

  def show?
    member_of?(record.tenant)
  end

  def create?
    member_of?(record.tenant || Current.tenant)
  end

  def pin_highlight?
    member_of?(record.tenant)
  end

  def retry_publish?
    member_of?(record.tenant)
  end
end
