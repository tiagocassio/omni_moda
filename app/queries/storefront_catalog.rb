# frozen_string_literal: true

# Read model for the public link-in-bio storefront. Resolves the active catalog
# through CTEs (filtered by the caller's scope fragment) and returns records
# hydrated with photos and variants for rendering.
#
# Must run inside OmniModa::TenantContext.with: RLS hides every row otherwise.
class StorefrontCatalog < ApplicationQuery
  Result = Data.define(:products, :categories, :uncategorized)

  PRODUCTS_SQL = <<~SQL
    WITH active_products AS (
      SELECT products.id, products.category, products.created_at
      FROM products
      WHERE products.id IN ({{scope}})
        AND products.tenant_id = :tenant_id
    )
    SELECT active_products.id, active_products.category
    FROM active_products
    ORDER BY active_products.created_at DESC, active_products.id DESC
  SQL

  CATEGORIES_SQL = <<~SQL
    WITH active_categories AS (
      SELECT products.category
      FROM products
      WHERE products.id IN ({{scope}})
        AND products.tenant_id = :tenant_id
    )
    SELECT DISTINCT active_categories.category
    FROM active_categories
    WHERE active_categories.category IS NOT NULL
      AND active_categories.category <> ''
    ORDER BY active_categories.category
  SQL

  private_constant :PRODUCTS_SQL, :CATEGORIES_SQL

  def initialize(scope:, tenant:)
    @scope = scope
    @tenant = tenant
  end

  def call
    ids = select_all(PRODUCTS_SQL, { tenant_id: @tenant.id }).map { |row| row["id"].to_i }
    products = hydrate_products(ids)
    categories = select_all(CATEGORIES_SQL, { tenant_id: @tenant.id }).map { |row| row["category"] }

    Result.new(
      products: products,
      categories: categories,
      uncategorized: products.any? { |product| product.category.blank? }
    )
  end

  private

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
end
