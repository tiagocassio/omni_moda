# frozen_string_literal: true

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

  # Membership lookups hit RLS-protected tables, so policies must be evaluated
  # inside OmniModa::TenantContext.with(tenant) (controllers already do this).
  def membership_for(tenant)
    return nil unless user && tenant

    tenant.memberships.includes(:role).find_by(user_id: user.id)
  end

  def allowed?(permission_key, action, tenant: Current.tenant, record: self.record)
    return true if super_admin?

    membership = membership_for(tenant)
    return false unless membership&.allows?(permission_key, action)

    branch_allowed?(membership, record)
  end

  def branch_allowed?(membership, record)
    return true if membership.tenant_scope?

    allowed_branch_ids = membership.assigned_branch_ids
    branch_id =
      if record.is_a?(Branch)
        record.id
      elsif record.respond_to?(:branch_id)
        record.branch_id
      end

    branch_id.blank? || allowed_branch_ids.include?(branch_id)
  end

  def tenant_for(record)
    record.is_a?(Tenant) ? record : record&.tenant
  end
end
