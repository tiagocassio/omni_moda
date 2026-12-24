# frozen_string_literal: true

require "rails_helper"

RSpec.describe Permission, type: :model do
  it "normalizes key and resource and exposes permission actions" do
    permission = described_class.create!(key: " Products ", resource: "Products")

    expect(permission.key).to eq("products")
    expect(permission.resource).to eq("products")
  end

  it "rejects duplicate keys and missing attributes" do
    described_class.create!(key: "products", resource: "products")
    duplicate = described_class.new(key: "products", resource: "products")
    invalid = described_class.new(key: "", resource: "")

    expect(duplicate).not_to be_valid
    expect(invalid).not_to be_valid
  end

  it "destroys its actions with the permission" do
    permission = described_class.create!(key: "inventory", resource: "inventory")
    permission.permission_actions.create!(action: "read")

    expect { permission.destroy }.to change(PermissionAction, :count).by(-1)
  end
end
