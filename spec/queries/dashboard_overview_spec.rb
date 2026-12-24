# frozen_string_literal: true

require "rails_helper"

RSpec.describe DashboardOverview do
  let(:tenant) { create(:tenant, name: "Ateliê Dashboard") }
  let!(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }

  def overview(scope_tenant = tenant)
    QueryBus.ask(described_class, tenant: scope_tenant)
  end

  it "aggregates operating metrics and recent lists inside the tenant" do
    active = create(:product, tenant: tenant, name: "Vestido Ateliê")
    inactive = create(:product, tenant: tenant, name: "Peça Arquivada", active: false)
    low_stock = create(:product_variant, product: active, tenant: tenant, branch: branch, sku: "ATL-001",
                       stock_total: 2, stock_reserved: 0, price_cents: 15_990)
    create(:product_variant, product: inactive, tenant: tenant, branch: branch, sku: "ATL-002",
           stock_total: 10, stock_reserved: 2, price_cents: 9_990)
    create(:order, :paid, tenant: tenant, branch: branch, customer_name: "Cliente Pago", total_cents: 15_990)
    create(:order, tenant: tenant, branch: branch, customer_name: "Cliente Pendente", total_cents: 8_000)
    create(:order, :cancelled, tenant: tenant, branch: branch, customer_name: "Cliente Cancelado")
    create(:conversation, tenant: tenant, branch: branch, customer_name: "Ana Inbox", status: "open")
    create(:conversation, tenant: tenant, branch: branch, customer_name: "Bia Handoff", status: "handoff")
    create(:conversation, tenant: tenant, branch: branch, customer_name: "Carla Fechada", status: "closed")
    create(:stock_reservation, tenant: tenant, branch: branch, product_variant: low_stock, expires_at: 10.minutes.from_now)

    result = within_tenant(tenant) { overview }

    expect(result.metrics.active_products).to eq(1)
    expect(result.metrics.total_products).to eq(2)
    expect(result.metrics.total_variants).to eq(2)
    expect(result.metrics.low_stock_variants).to eq(1)
    expect(result.metrics.total_orders).to eq(3)
    expect(result.metrics.pending_orders).to eq(1)
    expect(result.metrics.paid_orders).to eq(1)
    expect(result.metrics.revenue_cents).to eq(15_990)
    expect(result.metrics.open_conversations).to eq(2)
    expect(result.metrics.active_holds).to eq(1)
    expect(result.recent_orders.map(&:customer_name)).to include("Cliente Pago")
    expect(result.recent_conversations.map(&:customer_name)).to include("Ana Inbox", "Bia Handoff")
    expect(result.low_stock_variants.map(&:sku)).to eq([ "ATL-001" ])
  end

  it "isolates other tenants and fails closed without tenant context" do
    create(:product, tenant: tenant, name: "Minha Loja")
    other = create(:tenant, name: "Outra Loja")
    create(:product, tenant: other, name: "Outra Peça")

    isolation = within_tenant(tenant) { overview }
    expect(isolation.metrics.total_products).to eq(1)
    expect(isolation.recent_orders).to be_empty

    outside = ActiveRecord::Base.uncached { overview }
    expect(outside.metrics.total_products).to eq(0)
    expect(outside.metrics.total_orders).to eq(0)
    expect(outside.metrics.revenue_cents).to eq(0)
    expect(outside.recent_conversations).to be_empty
    expect(outside.low_stock_variants).to be_empty
  end
end
