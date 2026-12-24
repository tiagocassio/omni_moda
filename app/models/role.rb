# frozen_string_literal: true

class Role < ApplicationRecord
  belongs_to :tenant, optional: true
  has_many :role_permissions, dependent: :destroy
  has_many :permission_actions, through: :role_permissions
  has_many :permissions, through: :permission_actions
  has_many :memberships, dependent: :restrict_with_error

  normalizes :key, with: ->(key) { key.to_s.strip.downcase }

  validates :name, :key, presence: true
  validates :scope_type, inclusion: { in: %w[tenant branch] }
  validates :key, uniqueness: true, if: -> { tenant_id.nil? }
  validates :key, uniqueness: { scope: :tenant_id }, if: -> { tenant_id.present? }

  def system?
    tenant_id.nil?
  end

  def allows?(permission_key, action)
    permission_actions
      .joins(:permission)
      .where(permissions: { key: permission_key.to_s }, action: action.to_s)
      .exists?
  end
end
