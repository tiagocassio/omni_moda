# frozen_string_literal: true

module Checkout
  module Queries
    class OrdersSummary < ApplicationQuery
      Result = Data.define(:orders, :counts, :reservations, :reservation_counts, :total_cents) do
        def status_counts
          counts
        end

        def reservation_status_counts
          reservation_counts
        end
      end

      ORDERS_SQL = <<~SQL
        WITH filtered AS (
          SELECT orders.id, orders.created_at
          FROM orders
          LEFT JOIN conversations ON conversations.id = orders.conversation_id
          WHERE orders.id IN ({{scope}})
            AND orders.tenant_id = :tenant_id
            AND (:status = '' OR orders.status = :status)
            AND (:branch_id = '' OR orders.branch_id = NULLIF(:branch_id, '')::uuid)
            AND (
              :q = ''
              OR orders.code ILIKE :pattern
              OR COALESCE(orders.customer_name, '') ILIKE :pattern
              OR COALESCE(orders.customer_contact, '') ILIKE :pattern
              OR COALESCE(conversations.customer_name, '') ILIKE :pattern
            )
        )
        SELECT filtered.id
        FROM filtered
        ORDER BY filtered.created_at DESC, filtered.id DESC
      SQL

      ORDER_COUNTS_SQL = <<~SQL
        WITH filtered AS (
          SELECT orders.status
          FROM orders
          LEFT JOIN conversations ON conversations.id = orders.conversation_id
          WHERE orders.id IN ({{scope}})
            AND orders.tenant_id = :tenant_id
            AND (:branch_id = '' OR orders.branch_id = NULLIF(:branch_id, '')::uuid)
            AND (
              :q = ''
              OR orders.code ILIKE :pattern
              OR COALESCE(orders.customer_name, '') ILIKE :pattern
              OR COALESCE(orders.customer_contact, '') ILIKE :pattern
              OR COALESCE(conversations.customer_name, '') ILIKE :pattern
            )
        )
        SELECT filtered.status, COUNT(*) AS total
        FROM filtered
        GROUP BY filtered.status
      SQL

      RESERVATIONS_SQL = <<~SQL
        WITH filtered AS (
          SELECT stock_reservations.id, stock_reservations.created_at
          FROM stock_reservations
          WHERE stock_reservations.id IN ({{scope}})
            AND stock_reservations.tenant_id = :tenant_id
            AND (:reservation_status = '' OR stock_reservations.status = :reservation_status)
            AND (:branch_id = '' OR stock_reservations.branch_id = NULLIF(:branch_id, '')::uuid)
            AND (:q = '' OR COALESCE(stock_reservations.external_customer_reference, '') ILIKE :pattern)
        )
        SELECT filtered.id
        FROM filtered
        ORDER BY filtered.created_at DESC, filtered.id DESC
      SQL

      RESERVATION_COUNTS_SQL = <<~SQL
        WITH filtered AS (
          SELECT stock_reservations.status
          FROM stock_reservations
          WHERE stock_reservations.id IN ({{scope}})
            AND stock_reservations.tenant_id = :tenant_id
            AND (:branch_id = '' OR stock_reservations.branch_id = NULLIF(:branch_id, '')::uuid)
            AND (:q = '' OR COALESCE(stock_reservations.external_customer_reference, '') ILIKE :pattern)
        )
        SELECT filtered.status, COUNT(*) AS total
        FROM filtered
        GROUP BY filtered.status
      SQL

      private_constant :ORDERS_SQL, :ORDER_COUNTS_SQL, :RESERVATIONS_SQL, :RESERVATION_COUNTS_SQL

      def initialize(scope:, tenant:, params: {}, reservation_scope: nil)
        @scope = scope
        @tenant = tenant
        @params = normalize_params(params)
        @reservation_scope = reservation_scope || tenant.stock_reservations
      end

      def call
        orders = hydrate_orders(select_all(ORDERS_SQL, binds).map { |row| row["id"] })
        counts = select_all(ORDER_COUNTS_SQL, binds).to_h { |row| [ row["status"], row["total"].to_i ] }
        reservations = hydrate_reservations(select_all(RESERVATIONS_SQL, binds).map { |row| row["id"] })
        reservation_counts = select_all(RESERVATION_COUNTS_SQL, binds)
          .to_h { |row| [ row["status"], row["total"].to_i ] }

        Result.new(
          orders: orders,
          counts: counts,
          reservations: reservations,
          reservation_counts: reservation_counts,
          total_cents: orders.sum(&:total_cents)
        )
      end

      private

      def binds
        {
          tenant_id: @tenant.id,
          status: status,
          reservation_status: reservation_status,
          branch_id: branch_id,
          q: q,
          pattern: "%#{ActiveRecord::Base.sanitize_sql_like(q)}%"
        }
      end

      def hydrate_orders(ids)
        return [] if ids.empty?

        orders_by_id = Order.includes(:conversation, :branch, :stock_reservation, :order_items, :pix_payment)
          .where(id: ids).index_by(&:id)
        ids.filter_map { |id| orders_by_id[id] }
      end

      def hydrate_reservations(ids)
        return [] if ids.empty?

        reservations_by_id = StockReservation.includes(:branch, :conversation, product_variant: :product)
          .where(id: ids).index_by(&:id)
        ids.filter_map { |id| reservations_by_id[id] }
      end

      def select_all(sql, binds)
        fragments = {
          scope: @scope.select(:id).to_sql
        }
        if sql == RESERVATIONS_SQL || sql == RESERVATION_COUNTS_SQL
          fragments[:scope] = @reservation_scope.select(:id).to_sql
        end
        ActiveRecord::Base.connection.select_all(
          self.class.sanitize_with_fragments(sql, binds, **fragments)
        ).to_a
      end

      def normalize_params(params)
        raw = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h
        raw.with_indifferent_access.slice(:status, :reservation_status, :branch_id, :q)
      end

      def status
        value = @params[:status].to_s
        Order::STATUSES.include?(value) ? value : ""
      end

      def reservation_status
        value = @params[:reservation_status].to_s
        StockReservation::STATUSES.include?(value) ? value : ""
      end

      def branch_id
        @params[:branch_id].to_s.presence || ""
      end

      def q
        @params[:q].to_s.strip
      end
    end
  end
end
