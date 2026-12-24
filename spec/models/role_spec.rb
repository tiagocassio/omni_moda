# frozen_string_literal: true

require "rails_helper"

RSpec.describe Role, type: :model do
  let(:tenant) { create(:tenant) }

  it "seeds global system role templates with permission grants" do
    roles = RbacSeeder.seed_system!

    expect(roles.keys).to contain_exactly("tenant_owner", "branch_manager", "sales_attendant", "stock_operator")
    expect(roles.fetch("tenant_owner")).to be_system
    expect(roles.fetch("tenant_owner").allows?(:products, :create)).to be(true)
    expect(roles.fetch("stock_operator").allows?(:inventory, :adjust_stock)).to be(true)
    expect(roles.fetch("stock_operator").allows?(:products, :create)).to be(false)
  end

  it "allows tenant custom roles with the same key as a system template" do
    RbacSeeder.seed_system!
    custom = within_tenant(tenant) do
      described_class.create!(tenant: tenant, name: "Custom Owner", key: "tenant_owner", scope_type: "tenant")
    end

    expect(custom).to be_persisted
    expect(custom).not_to be_system
  end

  it "validates key uniqueness and scope type" do
    described_class.create!(tenant_id: nil, name: "System", key: "system-role", scope_type: "tenant")
    duplicate = described_class.new(tenant_id: nil, name: "Other", key: "system-role", scope_type: "tenant")
    invalid_scope = described_class.new(tenant_id: nil, name: "Bad", key: "bad", scope_type: "global")

    expect(duplicate).not_to be_valid
    expect(invalid_scope).not_to be_valid
  end
end
