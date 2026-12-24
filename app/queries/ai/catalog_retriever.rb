# frozen_string_literal: true

module Ai
  # Hybrid catalog retrieval used by the sales agent. Exact SKU/Instagram media
  # matches resolve first; otherwise pgvector cosine distance is blended with
  # full-text and keyword/category/tag matching. Always scoped by the caller's
  # tenant context so RLS fails closed outside OmniModa::TenantContext.with.
  class CatalogRetriever < ApplicationQuery
    Result = Data.define(
      :products, :product, :variant, :exact_match, :match_type, :query, :sku, :instagram_media_id
    ) do
      def results = products
      def matches = products
      def matched_product = product
      def matched_variant = variant
      def exact? = exact_match
    end

    SKU_PATTERN = /(?:\bSKU\b[\s:#-]*|(?<![A-Z0-9])SKU(?=[0-9]))([A-Z0-9][A-Z0-9._-]*)/i
    DEFAULT_LIMIT = 5
    MAX_LIMIT = 20
    MAX_DISTANCE = 0.85

    EXACT_SKU_SQL = <<~SQL
      WITH matched AS (
        SELECT pv.product_id, pv.id AS variant_id, pv.branch_id
        FROM product_variants pv
        JOIN products p ON p.id = pv.product_id
        WHERE p.id IN ({{scope}})
          AND p.tenant_id = :tenant_id
          AND p.active = TRUE
          AND pv.tenant_id = :tenant_id
          AND pv.sku = :sku
          AND (:branch_id IS NULL OR pv.branch_id = CAST(:branch_id AS uuid))
        ORDER BY pv.branch_id ASC, pv.id ASC
        LIMIT 1
      )
      SELECT matched.product_id, matched.variant_id, matched.branch_id
      FROM matched
    SQL

    EXACT_MEDIA_SQL = <<~SQL
      WITH matched AS (
        SELECT sp.product_id, sp.branch_id, sp.id AS social_post_id
        FROM social_posts sp
        JOIN products p ON p.id = sp.product_id
        WHERE p.id IN ({{scope}})
          AND p.tenant_id = :tenant_id
          AND p.active = TRUE
          AND sp.tenant_id = :tenant_id
          AND sp.instagram_media_id = :instagram_media_id
          AND (:branch_id IS NULL OR sp.branch_id = CAST(:branch_id AS uuid))
        ORDER BY sp.created_at DESC, sp.id DESC
        LIMIT 1
      )
      SELECT matched.product_id, matched.branch_id, matched.social_post_id
      FROM matched
    SQL

    HYBRID_SQL = <<~SQL
      WITH scored AS (
        SELECT p.id,
               p.created_at,
               CASE
                 WHEN p.embedding IS NOT NULL AND :embedding IS NOT NULL
                   THEN p.embedding <=> CAST(:embedding AS vector)
                 ELSE NULL
               END AS vector_distance,
               CASE
                 WHEN p.embedding IS NOT NULL AND :embedding IS NOT NULL
                   THEN 1 - LEAST(GREATEST(p.embedding <=> CAST(:embedding AS vector), 0), 1)
                 ELSE 0
               END AS vector_score,
               CASE
                 WHEN to_tsvector(
                   'simple',
                   concat_ws(' ', p.name, p.description, p.category, array_to_string(p.tags, ' '))
                 ) @@ websearch_to_tsquery('simple', :search_query)
                   THEN 1
                 ELSE 0
               END AS full_text_match,
               CASE
                 WHEN p.name ILIKE :pattern
                   OR COALESCE(p.category, '') ILIKE :pattern
                   OR COALESCE(p.description, '') ILIKE :pattern
                   OR EXISTS (
                     SELECT 1
                     FROM unnest(p.tags) AS tag
                     WHERE tag ILIKE :pattern
                   )
                   OR EXISTS (
                     SELECT 1
                     FROM product_variants pv
                     WHERE pv.product_id = p.id
                       AND pv.tenant_id = p.tenant_id
                       AND pv.sku ILIKE :pattern
                   )
                   THEN 1
                 ELSE 0
               END AS keyword_match
        FROM products p
        WHERE p.id IN ({{scope}})
          AND p.tenant_id = :tenant_id
          AND p.active = TRUE
          AND (:category = '' OR p.category = :category)
      )
      SELECT scored.id,
             (
               scored.vector_score * 0.55 +
               LEAST(0.45, (scored.full_text_match * 0.25) + (scored.keyword_match * 0.20))
             ) AS score,
             scored.vector_distance,
             scored.full_text_match,
             scored.keyword_match
      FROM scored
      WHERE scored.full_text_match = 1
         OR scored.keyword_match = 1
         OR (scored.vector_distance IS NOT NULL AND scored.vector_distance <= :max_distance)
      ORDER BY score DESC, scored.created_at DESC, scored.id DESC
      LIMIT :limit
    SQL

    private_constant :EXACT_SKU_SQL, :EXACT_MEDIA_SQL, :HYBRID_SQL

    def initialize(tenant:, query: nil, sku: nil, instagram_media_id: nil, category: nil, branch: nil,
                   branch_id: nil, limit: DEFAULT_LIMIT, scope: nil, max_distance: MAX_DISTANCE)
      @tenant = tenant
      @query = query.to_s.strip
      @sku = sku.to_s.strip.presence
      @instagram_media_id = instagram_media_id.to_s.strip.presence
      @category = category.to_s.strip
      @branch = branch
      @branch_id = branch&.id.presence || branch_id.to_s.presence
      @limit = limit.to_i.clamp(1, MAX_LIMIT)
      @scope = scope || tenant.products.active
      @max_distance = max_distance.to_f
    end

    def call
      exact = resolve_exact
      return build_exact_result(exact) if exact

      return empty_result if @query.blank?

      ids = hybrid_ids
      products = hydrate_products(ids)
      Result.new(
        products: products,
        product: products.first,
        variant: nil,
        exact_match: false,
        match_type: products.any? ? "hybrid" : "none",
        query: @query,
        sku: @sku,
        instagram_media_id: @instagram_media_id
      )
    end

    def self.extract_sku(text)
      text.to_s.match(SKU_PATTERN)&.[](1)&.upcase
    end

    private

    def resolve_exact
      sku = candidate_sku
      if sku.present?
        rows = select_all(EXACT_SKU_SQL, { tenant_id: @tenant.id, sku: sku, branch_id: @branch_id })
        row = rows.first
        return { kind: "sku", sku: sku, product_id: row["product_id"], variant_id: row["variant_id"],
                 branch_id: row["branch_id"] } if row
      end

      return if @instagram_media_id.blank?

      rows = select_all(EXACT_MEDIA_SQL, { tenant_id: @tenant.id, instagram_media_id: @instagram_media_id, branch_id: @branch_id })
      row = rows.first
      return unless row

      { kind: "instagram_media_id", sku: nil, product_id: row["product_id"], variant_id: nil, branch_id: row["branch_id"] }
    end

    def build_exact_result(exact)
      product = hydrate_products([ exact[:product_id] ]).first
      return empty_result if product.nil?

      variant = resolve_exact_variant(product, exact)
      Result.new(
        products: [ product ],
        product: product,
        variant: variant,
        exact_match: true,
        match_type: exact[:kind],
        query: @query,
        sku: exact[:sku] || variant&.sku,
        instagram_media_id: @instagram_media_id
      )
    end

    def resolve_exact_variant(product, exact)
      if exact[:variant_id].present?
        found = product.product_variants.find { |variant| variant.id == exact[:variant_id] }
        return found if found
      end

      variants = product.product_variants.to_a
      return nil if variants.empty?

      branch_id = exact[:branch_id] || @branch_id
      preferred = branch_id.present? ? variants.select { |variant| variant.branch_id == branch_id } : variants
      pool = preferred.presence || variants
      pool.find(&:in_stock?) || pool.first
    end

    def candidate_sku
      return @sku.upcase if @sku.present?

      extracted = self.class.extract_sku(@query)
      return extracted if extracted.present?

      if @query.match?(/\A[A-Z0-9][A-Z0-9._-]{1,}\z/i)
        return @query.upcase
      end

      nil
    end

    def hybrid_ids
      embedding = @query.present? ? Ai::EmbeddingService.call(@query) : nil
      binds = {
        tenant_id: @tenant.id,
        query: @query,
        search_query: @query,
        pattern: "%#{ActiveRecord::Base.sanitize_sql_like(@query)}%",
        category: @category,
        embedding: embedding ? "[#{embedding.join(',')}]" : nil,
        max_distance: @max_distance,
        limit: @limit
      }
      select_all(HYBRID_SQL, binds).map { |row| row["id"] }
    end

    def hydrate_products(ids)
      return [] if ids.empty?

      variants_scope = ProductVariant.where(tenant_id: @tenant.id, product_id: ids)
      variants_scope = variants_scope.where(branch_id: @branch_id) if @branch_id.present?
      variants_by_product = variants_scope.order(:branch_id, :sku, :id).to_a.group_by(&:product_id)
      products_by_id = Product.where(tenant_id: @tenant.id, id: ids).index_by(&:id)

      ids.filter_map do |id|
        product = products_by_id[id]
        next if product.nil?

        variants = variants_by_product[id] || []
        product.association(:product_variants).target = variants
        product.association(:product_variants).loaded!
        product
      end
    end

    def empty_result
      Result.new(
        products: [],
        product: nil,
        variant: nil,
        exact_match: false,
        match_type: "none",
        query: @query,
        sku: @sku,
        instagram_media_id: @instagram_media_id
      )
    end

    def select_all(sql, binds)
      ActiveRecord::Base.connection.select_all(
        self.class.sanitize_with_fragments(sql, binds, scope: @scope.select(:id).to_sql)
      ).to_a
    end
  end
end
