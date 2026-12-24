# frozen_string_literal: true

require "rails_helper"

RSpec.describe OrderItem, type: :model do
  let(:tenant) { create(:tenant) }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:order) { create(:order, tenant: tenant, branch: branch) }
  let(:variant) { create(:product_variant, product: create(:product, tenant: tenant), tenant: tenant, branch: branch) }

  it "validates snapshots, quantity and prices" do
    item = build(:order_item, order: order, tenant: tenant, branch: branch, product_variant: variant,
                sku_snapshot: "", title_snapshot: "", quantity: 0, unit_price_cents: -1, total_price_cents: -1)

    within_tenant(tenant, scope: "tenant") do
      expect(item).not_to be_valid
      expect(item.errors[:sku_snapshot]).to be_present
      expect(item.errors[:title_snapshot]).to be_present
      expect(item.errors[:quantity]).to be_present
      expect(item.errors[:unit_price_cents]).to be_present
      expect(item.errors[:total_price_cents]).to be_present
    end
  end

  it "rejects an order from another tenant or branch" do
    other_branch = create(:branch, tenant: tenant, name: "Filial Item", slug: "filial-item")
    item = build(:order_item, order: order, tenant: tenant, branch: other_branch, product_variant: variant)

    within_tenant(tenant, scope: "tenant") do
      expect(item).not_to be_valid
      expect(item.errors[:order]).to be_present
    end
  end
end
