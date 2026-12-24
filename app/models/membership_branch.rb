# frozen_string_literal: true

class MembershipBranch < ApplicationRecord
  include TenantScoped

  belongs_to :tenant
  belongs_to :membership
  belongs_to :branch

  validates :branch_id, uniqueness: { scope: :membership_id }
  validate :references_belong_to_tenant

  private

  def references_belong_to_tenant
    return if tenant_id.nil?

    errors.add(:membership, :tenant_mismatch) if membership && membership.tenant_id != tenant_id
    errors.add(:branch, :tenant_mismatch) if branch && branch.tenant_id != tenant_id
  end
end
