# frozen_string_literal: true

require "rails_helper"

RSpec.describe RolePermission, type: :model do
  it "enforces one grant per role and permission action" do
    role = RbacSeeder.seed_system!.fetch("tenant_owner")
    permission = Permission.find_by!(key: "products")
    action = PermissionAction.find_by!(permission: permission, action: "read")
    described_class.find_or_create_by!(role: role, permission_action: action)
    duplicate = described_class.new(role: role, permission_action: action)

    expect(duplicate).not_to be_valid
  end
end
