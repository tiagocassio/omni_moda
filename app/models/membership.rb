class Membership < ApplicationRecord
  include TenantScoped

  belongs_to :user

  enum :role, { owner: "owner", staff: "staff" }, default: "staff", validate: true

  validates :user_id, uniqueness: { scope: :tenant_id }
end
