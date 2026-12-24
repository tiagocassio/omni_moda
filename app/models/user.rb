class User < ApplicationRecord
  has_secure_password

  # admin marks a platform-wide OmniModa super admin, not a tenant role.
  # Tenant roles are stored in Membership#role (Role) and its permission grants.
  has_many :memberships, dependent: :destroy
  has_many :tenants, through: :memberships

  normalizes :email, with: ->(email) { email.to_s.strip.downcase }
  normalizes :name, with: ->(name) { name.to_s.strip }

  validates :email, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :name, presence: true
  validates :password, length: { minimum: 8 }, allow_nil: true

  def super_admin?
    admin?
  end
end
