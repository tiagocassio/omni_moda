# frozen_string_literal: true

class RolePermission < ApplicationRecord
  belongs_to :role
  belongs_to :permission_action

  validates :permission_action_id, uniqueness: { scope: :role_id }
end
