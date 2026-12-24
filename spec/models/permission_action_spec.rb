# frozen_string_literal: true

require "rails_helper"

RSpec.describe PermissionAction, type: :model do
  let(:permission) { Permission.create!(key: "inventory", resource: "inventory") }

  it "normalizes the action and enforces uniqueness per permission" do
    action = described_class.create!(permission: permission, action: " Adjust_Stock ")
    duplicate = described_class.new(permission: permission, action: "adjust_stock")

    expect(action.action).to eq("adjust_stock")
    expect(duplicate).not_to be_valid
  end

  it "requires an action" do
    expect(described_class.new(permission: permission, action: "")).not_to be_valid
  end
end
