# frozen_string_literal: true

# Read model for the admin catalog list. Applies category/status/search filters
# in a CTE (searching product names, categories and variant SKUs) and returns
# products hydrated with photos and variants plus the tenant category options.
#
# Must run inside OmniModa::TenantContext.with: RLS hides every row otherwise.
class AdminProductCatalog < ApplicationQuery
  Result = Data.define(:products, :categories)

  PRODUCTS_SQL = <<~SQL
    WITH filtered_products AS (
      SELECT products.id, products.created_at
      FROM products
      WHERE products.id IN ({{scope}})
        AND products.tenant_id = :tenant_id
        AND (:category = '' OR products.category = :category)
        AND (
          :status = ''
          OR (:status = 'active' AND products.active = TRUE)
          OR (:status = 'inactive' AND products.active = FALSE)
        )
        AND (
          :q = ''
          OR products.name ILIKE :pattern
          OR COALESCE(products.category, '') ILIKE :pattern
          OR EXISTS (
            SELECT 1
            FROM product_variants
            WHERE product_variants.product_id = products.id
              AND product_variants.sku ILIKE :pattern
          )
        )
    )
    SELECT filtered_products.id
    FROM filtered_products
    ORDER BY filtered_products.created_at DESC, filtered_products.id DESC
  SQL

  CATEGORIES_SQL = <<~SQL
    WITH tenant_categories AS (
      SELECT products.category
      FROM products
      WHERE products.id IN ({{scope}})
        AND products.tenant_id = :tenant_id
    )
    SELECT DISTINCT tenant_categories.category
    FROM tenant_categories
    WHERE tenant_categories.category IS NOT NULL
      AND tenant_categories.category <> ''
    ORDER BY tenant_categories.category
  SQL

  private_constant :PRODUCTS_SQL, :CATEGORIES_SQL

  def initialize(scope:, tenant:, params: {})
    @scope = scope
    @tenant = tenant
    @params = normalize_params(params)
  end

  def call
    ids = select_all(PRODUCTS_SQL, product_binds).map { |row| row["id"].to_i }
    categories = select_all(CATEGORIES_SQL, { tenant_id: @tenant.id }).map { |row| row["category"] }

    Result.new(products: hydrate_products(ids), categories: categories)
  end

  private

  def product_binds
    {
      tenant_id: @tenant.id,
      category: category,
      status: status,
      q: q,
      pattern: "%#{ActiveRecord::Base.sanitize_sql_like(q)}%"
    }
  end

  def hydrate_products(ids)
    return [] if ids.empty?

    products_by_id = Product.with_attached_photos.includes(:product_variants).where(id: ids).index_by(&:id)
    ids.filter_map { |id| products_by_id[id] }
  end

  def select_all(sql, binds)
    ActiveRecord::Base.connection.select_all(
      self.class.sanitize_with_fragments(sql, binds, scope: @scope.select(:id).to_sql)
    ).to_a
  end

  def normalize_params(params)
    raw = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h
    raw.with_indifferent_access.slice(:q, :category, :status)
  end

  def q
    @params[:q].to_s.strip
  end

  def category
    @params[:category].to_s
  end

  def status
    value = @params[:status].to_s
    %w[active inactive].include?(value) ? value : ""
  end
end
