# frozen_string_literal: true

class PermissionAction < ApplicationRecord
  belongs_to :permission
  has_many :role_permissions, dependent: :destroy

  normalizes :action, with: ->(action) { action.to_s.strip.downcase }

  validates :action, presence: true, uniqueness: { scope: :permission_id }
end
