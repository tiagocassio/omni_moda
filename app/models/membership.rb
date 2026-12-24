# frozen_string_literal: true

class Membership < ApplicationRecord
  include TenantScoped

  belongs_to :user
  belongs_to :role
  has_many :membership_branches, dependent: :destroy
  has_many :branches, through: :membership_branches

  validates :user_id, uniqueness: { scope: :tenant_id }
  validate :role_matches_tenant

  def tenant_scope?
    role&.scope_type == "tenant"
  end

  def branch_scope?
    role&.scope_type == "branch"
  end

  def allows?(permission_key, action)
    role.present? && role.allows?(permission_key, action)
  end

  def assigned_branch_ids
    membership_branches.pluck(:branch_id)
  end

  private

  def role_matches_tenant
    return if role.nil? || tenant_id.nil?
    return if role.tenant_id.nil? || role.tenant_id == tenant_id

    errors.add(:role, :tenant_mismatch)
  end
end
