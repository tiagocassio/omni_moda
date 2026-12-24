# frozen_string_literal: true

# Editorial overview for the signed-in tenant: one CTE for the operating metrics
# plus short, bounded lists for the counter's recent activity. Must run inside
# OmniModa::TenantContext.with so RLS enforces tenant and branch scope.
class DashboardOverview < ApplicationQuery
  LOW_STOCK_THRESHOLD = 3
  RECENT_LIMIT = 5

  Metrics = Data.define(
    :active_products,
    :total_products,
    :total_variants,
    :low_stock_variants,
    :pending_orders,
    :paid_orders,
    :total_orders,
    :revenue_cents,
    :open_conversations,
    :active_holds
  )

  Result = Data.define(:metrics, :recent_orders, :recent_conversations, :low_stock_variants)

  METRICS_SQL = <<~SQL
    WITH product_metrics AS (
      SELECT COUNT(*) AS total_products,
             COUNT(*) FILTER (WHERE active = TRUE) AS active_products
      FROM products
      WHERE tenant_id = :tenant_id
    ),
    variant_metrics AS (
      SELECT COUNT(*) AS total_variants,
             COUNT(*) FILTER (WHERE stock_total - stock_reserved <= :low_stock_threshold) AS low_stock_variants
      FROM product_variants
      WHERE tenant_id = :tenant_id
    ),
    order_metrics AS (
      SELECT COUNT(*) AS total_orders,
             COUNT(*) FILTER (WHERE status = 'pending_payment') AS pending_orders,
             COUNT(*) FILTER (WHERE status = 'paid') AS paid_orders,
             COALESCE(SUM(total_cents) FILTER (WHERE status = 'paid'), 0) AS revenue_cents
      FROM orders
      WHERE tenant_id = :tenant_id
    ),
    conversation_metrics AS (
      SELECT COUNT(*) FILTER (WHERE status IN ('open', 'handoff')) AS open_conversations
      FROM conversations
      WHERE tenant_id = :tenant_id
    ),
    hold_metrics AS (
      SELECT COUNT(*) AS active_holds
      FROM stock_reservations
      WHERE tenant_id = :tenant_id
        AND status = 'active'
        AND expires_at > NOW()
    )
    SELECT * FROM product_metrics, variant_metrics, order_metrics, conversation_metrics, hold_metrics
  SQL

  private_constant :METRICS_SQL

  def initialize(tenant:)
    @tenant = tenant
  end

  def call
    Result.new(
      metrics: metrics,
      recent_orders: recent_orders,
      recent_conversations: recent_conversations,
      low_stock_variants: low_stock_variants
    )
  end

  private

  def metrics
    row = ActiveRecord::Base.connection.select_all(
      ActiveRecord::Base.sanitize_sql_array([ METRICS_SQL, binds ])
    ).first || {}

    Metrics.new(
      active_products: row["active_products"].to_i,
      total_products: row["total_products"].to_i,
      total_variants: row["total_variants"].to_i,
      low_stock_variants: row["low_stock_variants"].to_i,
      pending_orders: row["pending_orders"].to_i,
      paid_orders: row["paid_orders"].to_i,
      total_orders: row["total_orders"].to_i,
      revenue_cents: row["revenue_cents"].to_i,
      open_conversations: row["open_conversations"].to_i,
      active_holds: row["active_holds"].to_i
    )
  end

  def binds
    { tenant_id: @tenant.id, low_stock_threshold: LOW_STOCK_THRESHOLD }
  end

  def recent_orders
    Order.includes(:branch, :order_items, :pix_payment)
      .where(tenant_id: @tenant.id)
      .recent
      .limit(RECENT_LIMIT)
      .to_a
  end

  def recent_conversations
    Conversation.includes(:branch)
      .where(tenant_id: @tenant.id)
      .order(Arel.sql("COALESCE(last_message_at, created_at) DESC, id DESC"))
      .limit(RECENT_LIMIT)
      .to_a
  end

  def low_stock_variants
    ProductVariant.includes(:product, :branch)
      .where(tenant_id: @tenant.id)
      .where("stock_total - stock_reserved <= ?", LOW_STOCK_THRESHOLD)
      .order(Arel.sql("stock_total - stock_reserved ASC, sku ASC"))
      .limit(RECENT_LIMIT)
      .to_a
  end
end
