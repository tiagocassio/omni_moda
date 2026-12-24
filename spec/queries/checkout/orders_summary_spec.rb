# frozen_string_literal: true

require "rails_helper"

RSpec.describe Checkout::Queries::OrdersSummary do
  let(:tenant) { create(:tenant, slug: "orders-summary-store") }
  let!(:hq) { within_tenant(tenant) { tenant.headquarters_branch } }
  let!(:second_branch) { create(:branch, tenant: tenant, name: "Filial Pedidos", slug: "filial-pedidos") }
  let!(:order_hq) do
    create(:order, tenant: tenant, branch: hq, code: "ORD-HQ1", customer_name: "Ana Pedido",
           status: "pending_payment", total_cents: 10_000, subtotal_cents: 10_000)
  end
  let!(:order_second) do
    create(:order, :paid, tenant: tenant, branch: second_branch, code: "ORD-FIL1", customer_name: "Beatriz Filial",
           total_cents: 20_000, subtotal_cents: 20_000)
  end
  let!(:reservation_hq) { create(:stock_reservation, tenant: tenant, branch: hq, external_customer_reference: "ana-ref") }
  let!(:reservation_second) do
    create(:stock_reservation, tenant: tenant, branch: second_branch, external_customer_reference: "beatriz-ref")
  end
  let!(:other_tenant_order) { create(:order, tenant: create(:tenant), code: "ORD-OTHER") }

  def query(params = {})
    QueryBus.ask(
      described_class,
      scope: tenant.orders,
      reservation_scope: tenant.stock_reservations,
      tenant: tenant,
      params: params
    )
  end

  it "lists orders and reservations with counts and totals inside the tenant" do
    result = within_tenant(tenant, scope: "tenant") { query }

    expect(result.orders.map(&:id)).to contain_exactly(order_hq.id, order_second.id)
    expect(result.orders.map(&:id)).not_to include(other_tenant_order.id)
    expect(result.counts).to include("pending_payment" => 1, "paid" => 1)
    expect(result.total_cents).to eq(30_000)
    expect(result.reservations.map(&:id)).to contain_exactly(reservation_hq.id, reservation_second.id)
    expect(result.reservation_counts).to include("active" => 2)
  end

  it "filters by status, branch and search term" do
    within_tenant(tenant, scope: "tenant") do
      expect(query(status: "paid").orders.map(&:id)).to eq([ order_second.id ])
      expect(query(branch_id: hq.id).orders.map(&:id)).to eq([ order_hq.id ])
      expect(query(q: "beatriz").orders.map(&:id)).to eq([ order_second.id ])
      expect(query(reservation_status: "active", q: "beatriz").reservations.map(&:id)).to eq([ reservation_second.id ])
    end
  end

  it "respects branch RLS scope" do
    result = OmniModa::TenantContext.with(tenant, branch: hq) { query }

    expect(result.orders.map(&:id)).to eq([ order_hq.id ])
    expect(result.reservations.map(&:id)).to eq([ reservation_hq.id ])
  end

  it "fails closed outside tenant context and isolates other tenants" do
    expect(query.orders).to be_empty
    expect(query.reservations).to be_empty

    other_tenant = other_tenant_order.tenant
    other_result = within_tenant(other_tenant, scope: "tenant") do
      QueryBus.ask(described_class, scope: other_tenant.orders, tenant: other_tenant, params: {})
    end
    expect(other_result.orders.map(&:id)).to eq([ other_tenant_order.id ])
  end
end
