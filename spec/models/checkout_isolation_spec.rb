# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Checkout RLS isolation" do
  let(:tenant_a) { create(:tenant, slug: "checkout-a") }
  let(:tenant_b) { create(:tenant, slug: "checkout-b") }
  let!(:hq_a) { within_tenant(tenant_a) { tenant_a.headquarters_branch } }
  let!(:second_a) { create(:branch, tenant: tenant_a, name: "Filial Checkout", slug: "filial-checkout") }
  let!(:hq_b) { within_tenant(tenant_b) { tenant_b.headquarters_branch } }

  let!(:variant_hq_a) { create(:product_variant, product: create(:product, tenant: tenant_a), tenant: tenant_a, branch: hq_a) }
  let!(:variant_second_a) do
    create(:product_variant, product: create(:product, tenant: tenant_a), tenant: tenant_a, branch: second_a)
  end
  let!(:variant_hq_b) { create(:product_variant, product: create(:product, tenant: tenant_b), tenant: tenant_b, branch: hq_b) }

  let!(:reservation_hq_a) { create(:stock_reservation, tenant: tenant_a, branch: hq_a, product_variant: variant_hq_a) }
  let!(:reservation_second_a) do
    create(:stock_reservation, tenant: tenant_a, branch: second_a, product_variant: variant_second_a)
  end
  let!(:reservation_hq_b) { create(:stock_reservation, tenant: tenant_b, branch: hq_b, product_variant: variant_hq_b) }

  let!(:order_hq_a) do
    create(:order, tenant: tenant_a, branch: hq_a, stock_reservation: reservation_hq_a)
  end
  let!(:order_second_a) do
    create(:order, tenant: tenant_a, branch: second_a, stock_reservation: reservation_second_a)
  end
  let!(:order_hq_b) { create(:order, tenant: tenant_b, branch: hq_b, stock_reservation: reservation_hq_b) }

  let!(:item_hq_a) do
    create(:order_item, order: order_hq_a, tenant: tenant_a, branch: hq_a, product_variant: variant_hq_a)
  end
  let!(:item_second_a) do
    create(:order_item, order: order_second_a, tenant: tenant_a, branch: second_a, product_variant: variant_second_a)
  end
  let!(:item_hq_b) do
    create(:order_item, order: order_hq_b, tenant: tenant_b, branch: hq_b, product_variant: variant_hq_b)
  end

  let!(:payment_hq_a) { create(:pix_payment, order: order_hq_a, tenant: tenant_a, branch: hq_a) }
  let!(:payment_second_a) { create(:pix_payment, order: order_second_a, tenant: tenant_a, branch: second_a) }
  let!(:payment_hq_b) { create(:pix_payment, order: order_hq_b, tenant: tenant_b, branch: hq_b) }

  before do
    skip "RLS not enforced for superuser" if bypass_rls?
  end

  def bypass_rls?
    ActiveRecord::Base.connection.select_value(
      "SELECT rolsuper OR rolbypassrls FROM pg_roles WHERE rolname = current_user"
    )
  end

  it "fails closed without tenant context" do
    expect(StockReservation.count).to eq(0)
    expect(Order.count).to eq(0)
    expect(OrderItem.count).to eq(0)
    expect(PixPayment.count).to eq(0)
  end

  it "isolates tenants and branches for all checkout tables" do
    within_tenant(tenant_a, scope: "tenant") do
      expect(StockReservation.pluck(:id)).to contain_exactly(reservation_hq_a.id, reservation_second_a.id)
      expect(Order.pluck(:id)).to contain_exactly(order_hq_a.id, order_second_a.id)
      expect(OrderItem.pluck(:id)).to contain_exactly(item_hq_a.id, item_second_a.id)
      expect(PixPayment.pluck(:id)).to contain_exactly(payment_hq_a.id, payment_second_a.id)
    end

    OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
      expect(StockReservation.pluck(:id)).to eq([ reservation_hq_a.id ])
      expect(Order.pluck(:id)).to eq([ order_hq_a.id ])
      expect(OrderItem.pluck(:id)).to eq([ item_hq_a.id ])
      expect(PixPayment.pluck(:id)).to eq([ payment_hq_a.id ])
    end

    OmniModa::TenantContext.with(tenant_a, branch: second_a) do
      expect(StockReservation.pluck(:id)).to eq([ reservation_second_a.id ])
      expect(Order.pluck(:id)).to eq([ order_second_a.id ])
      expect(OrderItem.pluck(:id)).to eq([ item_second_a.id ])
      expect(PixPayment.pluck(:id)).to eq([ payment_second_a.id ])
    end
  end

  it "rejects cross-branch inserts on stock_reservations" do
    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        StockReservation.new(
          tenant: tenant_a, branch: second_a, product_variant: variant_second_a, external_customer_reference: "x",
          quantity: 1, status: "active", expires_at: 5.minutes.from_now, metadata: {}
        ).save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "rejects cross-tenant inserts on orders" do
    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        Order.new(
          tenant: tenant_b, branch: hq_b, code: "ORD-X", customer_name: "Ana", customer_contact: "5511",
          channel: "storefront", status: "pending_payment", subtotal_cents: 1, total_cents: 1, metadata: {}
        ).save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "rejects cross-branch inserts on order_items" do
    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        OrderItem.new(
          tenant: tenant_a, branch: second_a, order: order_second_a, product_variant: variant_second_a,
          sku_snapshot: "SKU", title_snapshot: "Title", quantity: 1, unit_price_cents: 1, total_price_cents: 1
        ).save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "rejects cross-tenant inserts on pix_payments" do
    expect do
      OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
        PixPayment.new(
          tenant: tenant_b, branch: hq_b, order: order_hq_b, provider: "stub", external_reference: "PIX-X",
          status: "pending", amount_cents: 1, expires_at: 5.minutes.from_now, raw_payload: {}
        ).save!(validate: false)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /row-level security/i)
  end

  it "cannot update or delete another branch through the active scope" do
    changed = OmniModa::TenantContext.with(tenant_a, branch: hq_a) do
      [
        StockReservation.where(id: reservation_second_a.id).update_all(status: "expired"),
        Order.where(id: order_second_a.id).update_all(status: "cancelled"),
        OrderItem.where(id: item_second_a.id).delete_all,
        PixPayment.where(id: payment_second_a.id).update_all(status: "failed")
      ]
    end
    expect(changed).to eq([ 0, 0, 0, 0 ])

    within_tenant(tenant_a, scope: "tenant") do
      expect(StockReservation.find(reservation_second_a.id).status).to eq("active")
      expect(Order.find(order_second_a.id).status).to eq("pending_payment")
      expect(OrderItem.exists?(item_second_a.id)).to be(true)
      expect(PixPayment.find(payment_second_a.id).status).to eq("pending")
    end
  end

  it "uses uuid casts in the RLS policies" do
    %i[stock_reservations orders order_items pix_payments].each do |table|
      sql = OmniModa::TenantRlsPolicies.tenant_table_policies_for(table)
      expect(sql).to include("::uuid")
      expect(sql).to include("::uuid[]")
      expect(sql).not_to include("::bigint")
    end
  end
end
