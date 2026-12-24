# frozen_string_literal: true

module Ai
  module Queries
    # Real-time available stock per variant and branch for the deterministic
    # stock tool. Runs inside OmniModa::TenantContext.with so RLS stays enforced.
    class BranchStock < ApplicationQuery
      Result = Data.define(:variants, :total_available, :product_id, :branch_id)

      UUID_PATTERN = /\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i

      STOCK_SQL = <<~SQL
        WITH stock AS (
          SELECT pv.id AS variant_id,
                 pv.product_id,
                 pv.branch_id,
                 b.name AS branch_name,
                 pv.sku,
                 pv.color,
                 pv.size,
                 pv.price_cents,
                 pv.stock_total,
                 pv.stock_reserved,
                 (pv.stock_total - pv.stock_reserved) AS available_stock
          FROM product_variants pv
          JOIN products p ON p.id = pv.product_id
          JOIN branches b ON b.id = pv.branch_id
          WHERE pv.id IN ({{scope}})
            AND pv.tenant_id = :tenant_id
            AND pv.product_id = CAST(:product_id AS uuid)
            AND p.tenant_id = :tenant_id
            AND p.active = TRUE
            AND b.tenant_id = :tenant_id
            AND b.active = TRUE
            AND (:branch_id IS NULL OR pv.branch_id = CAST(:branch_id AS uuid))
        )
        SELECT stock.variant_id,
               stock.product_id,
               stock.branch_id,
               stock.branch_name,
               stock.sku,
               stock.color,
               stock.size,
               stock.price_cents,
               stock.stock_total,
               stock.stock_reserved,
               stock.available_stock
        FROM stock
        ORDER BY stock.branch_name ASC, stock.size ASC NULLS LAST, stock.color ASC NULLS LAST, stock.sku ASC
      SQL

      private_constant :UUID_PATTERN, :STOCK_SQL

      def initialize(tenant:, product_id:, branch_id: nil, scope: nil)
        @tenant = tenant
        @product_id = product_id.to_s
        @branch_id = branch_id.to_s.presence
        @scope = scope || ProductVariant.where(tenant_id: tenant.id)
      end

      def call
        return empty_result unless valid_uuid?(@product_id)
        return empty_result if @branch_id.present? && !valid_uuid?(@branch_id)

        rows = select_all
        variants = rows.map { |row| row.to_h.with_indifferent_access }
        Result.new(
          variants: variants,
          total_available: variants.sum { |variant| variant[:available_stock].to_i },
          product_id: @product_id,
          branch_id: @branch_id
        )
      end

      private

      def select_all
        binds = { tenant_id: @tenant.id, product_id: @product_id, branch_id: @branch_id }
        ActiveRecord::Base.connection.select_all(
          self.class.sanitize_with_fragments(STOCK_SQL, binds, scope: @scope.select(:id).to_sql)
        ).to_a
      end

      def empty_result
        Result.new(variants: [], total_available: 0, product_id: @product_id, branch_id: @branch_id)
      end

      def valid_uuid?(value)
        value.to_s.match?(UUID_PATTERN)
      end
    end
  end
end
