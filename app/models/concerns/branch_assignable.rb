# frozen_string_literal: true

# Assigns branch-scoped records to the active branch (or headquarters fallback)
# so single-store tenants and admin requests without an explicit branch keep working.
module BranchAssignable
  extend ActiveSupport::Concern

  included do
    before_validation :assign_branch, on: :create
    validate :branch_belongs_to_tenant
  end

  private

  def assign_branch
    return if branch_id.present?

    self.branch_id = OmniModa::TenantContext.current_branch_id
    return if branch_id.present? || tenant_id.blank?

    self.branch_id = Branch.where(tenant_id: tenant_id)
                           .order(is_headquarters: :desc, id: :asc)
                           .pick(:id)
  end

  def branch_belongs_to_tenant
    return if branch.nil? || tenant_id.nil?
    return if branch.tenant_id == tenant_id

    errors.add(:branch, :tenant_mismatch)
  end
end
