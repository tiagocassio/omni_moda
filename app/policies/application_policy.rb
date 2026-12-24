class ApplicationPolicy
  attr_reader :user, :record

  def initialize(user, record)
    @user = user
    @record = record
  end

  def index?
    false
  end

  def show?
    false
  end

  def create?
    false
  end

  def new?
    create?
  end

  def update?
    false
  end

  def edit?
    update?
  end

  def destroy?
    false
  end

  private

  def super_admin?
    user&.super_admin? || false
  end

  # Membership lookups hit an RLS-protected table, so policies must be evaluated
  # inside OmniModa::TenantContext.with(tenant) (controllers already do this).
  def membership_for(tenant)
    return nil unless user && tenant

    tenant.memberships.find_by(user_id: user.id)
  end

  def member_of?(tenant)
    super_admin? || membership_for(tenant).present?
  end

  def owner_of?(tenant)
    super_admin? || membership_for(tenant)&.owner? || false
  end
end
