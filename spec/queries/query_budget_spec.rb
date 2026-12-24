# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Query budgets under RLS" do
  let!(:tenant) { create(:tenant, slug: "budget-store") }
  let!(:products) do
    3.times.map do |index|
      product = create(:product, tenant: tenant, name: "Budget Product #{index}", category: "Budget")
      create(:product_variant, product: product, sku: "BUDGET-#{index}")
      product
    end
  end

  IGNORED_SQL = /\A\s*(BEGIN|COMMIT|ROLLBACK|SAVEPOINT|RELEASE SAVEPOINT)\b/i

  def query_count
    count = 0
    callback = lambda do |_name, _start, _finish, _id, payload|
      next if payload[:name] == "SCHEMA" || payload[:cached]
      next if payload[:sql].to_s.match?(IGNORED_SQL)

      count += 1
    end

    within_tenant(tenant) do
      ActiveRecord::Base.uncached do
        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
      end
    end
    count
  end

  it "keeps StorefrontCatalog at a constant query budget as the catalog grows" do
    before_count = query_count { QueryBus.ask(StorefrontCatalog, scope: tenant.products.active, tenant: tenant) }

    within_tenant(tenant) do
      3.times do |index|
        extra = create(:product, tenant: tenant, name: "Extra #{index}", category: "Extra")
        create(:product_variant, product: extra, sku: "EXTRA-#{index}")
      end
    end

    after_count = query_count { QueryBus.ask(StorefrontCatalog, scope: tenant.products.active, tenant: tenant) }

    expect(before_count).to be <= 8
    expect(after_count).to eq(before_count)
  end

  it "keeps AdminProductCatalog at a constant query budget as the catalog grows" do
    params = { q: "Budget", status: "active", category: "" }
    before_count = query_count do
      QueryBus.ask(AdminProductCatalog, scope: tenant.products.active, tenant: tenant, params: params)
    end

    within_tenant(tenant) do
      3.times do |index|
        extra = create(:product, tenant: tenant, name: "Budget Extra #{index}", category: "Budget")
        create(:product_variant, product: extra, sku: "BUDGET-EXTRA-#{index}")
      end
    end

    after_count = query_count do
      QueryBus.ask(AdminProductCatalog, scope: tenant.products.active, tenant: tenant, params: params)
    end

    expect(before_count).to be <= 8
    expect(after_count).to eq(before_count)
  end

  it "fails closed with empty results outside a tenant context" do
    result = nil
    ActiveRecord::Base.uncached do
      result = QueryBus.ask(StorefrontCatalog, scope: tenant.products.active, tenant: tenant)
    end

    expect(result.products).to be_empty
    expect(result.categories).to be_empty
  end
end
