# frozen_string_literal: true

class Permission < ApplicationRecord
  has_many :permission_actions, dependent: :destroy
  has_many :role_permissions, through: :permission_actions
  has_many :roles, through: :role_permissions

  normalizes :key, :resource, with: ->(value) { value.to_s.strip.downcase }

  validates :key, presence: true, uniqueness: true
  validates :resource, presence: true
end
