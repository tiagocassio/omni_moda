class Product < ApplicationRecord
  include TenantScoped

  PHOTO_CONTENT_TYPES = %w[image/jpeg image/png image/webp].freeze
  MAX_PHOTO_SIZE = 5.megabytes

  has_neighbors :embedding

  belongs_to :tenant
  has_many :product_variants, dependent: :destroy, inverse_of: :product
  has_many :social_posts, dependent: :destroy
  has_many :try_on_jobs, dependent: :restrict_with_error
  has_many_attached :photos

  accepts_nested_attributes_for :product_variants, allow_destroy: true, reject_if: :reject_variant?

  normalizes :name, with: ->(name) { name.to_s.strip }
  normalizes :slug, with: ->(slug) { slug.to_s.strip.downcase }
  normalizes :category, with: ->(category) { category.to_s.strip.presence }
  normalizes :tags, with: ->(tags) do
    Array(tags).map { |tag| tag.to_s.strip.downcase }.reject(&:blank?).uniq
  end

  before_validation :assign_slug, if: -> { slug.blank? }

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: { scope: :tenant_id },
                   format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/ }
  validates :active, inclusion: { in: [ true, false ] }
  validate :photos_are_acceptable

  scope :active, -> { where(active: true) }
  scope :search, ->(query) do
    term = "%#{sanitize_sql_like(query.to_s.strip)}%"
    left_joins(:product_variants)
      .where(
        "products.name ILIKE :term OR products.category ILIKE :term OR product_variants.sku ILIKE :term",
        term: term
      )
      .distinct
  end

  after_commit :enqueue_embedding_generation, on: %i[ create update ], if: :embedding_source_changed?

  # Comma-separated form input for the text[] tags column.
  def tags_list=(value)
    self.tags = self.class.parse_tags(value)
  end

  def tags_list
    tags.join(", ")
  end

  def self.parse_tags(value)
    return [] if value.blank?

    values = value.is_a?(String) ? value.split(",") : Array(value)
    values.map { |tag| tag.to_s.strip.downcase }.reject(&:blank?).uniq
  end

  # Clean searchable payload sent to the embedding provider.
  def embedding_text
    parts = [ "name: #{name}" ]
    parts << "description: #{description}" if description.present?
    parts << "category: #{category}" if category.present?
    parts << "tags: #{tags.join(', ')}" if tags.present?
    parts.join("\n")
  end

  def available_stock
    variants_for_stock.sum(&:available_stock)
  end

  def in_stock?
    variants_for_stock.any?(&:in_stock?)
  end

  def price_range_brl
    prices = variants_for_stock.map(&:price_cents).compact.uniq.sort
    return nil if prices.empty?
    return ProductVariant.format_brl(prices.first) if prices.one?

    "#{ProductVariant.format_brl(prices.first)} – #{ProductVariant.format_brl(prices.last)}"
  end

  def display_price_brl
    price_range_brl || ProductVariant.format_brl(0)
  end

  private

  def variants_for_stock
    product_variants.loaded? ? product_variants : product_variants.to_a
  end

  def reject_variant?(attributes)
    attributes["sku"].blank? && attributes["color"].blank? && attributes["size"].blank?
  end

  def assign_slug
    base = name.to_s.parameterize
    return if base.blank?

    candidate = base
    suffix = 2
    scope = Product.where(tenant_id: tenant_id).where.not(id: id)
    while scope.exists?(slug: candidate)
      candidate = "#{base}-#{suffix}"
      suffix += 1
    end
    self.slug = candidate
  end

  def embedding_source_changed?
    saved_change_to_name? || saved_change_to_description? ||
      saved_change_to_category? || saved_change_to_tags?
  end

  def enqueue_embedding_generation
    Catalog::GenerateProductEmbeddingJob.perform_later(id, tenant_id)
  end

  def photos_are_acceptable
    photos.each do |photo|
      blob = photo.blob
      errors.add(:photos, :content_type_invalid) unless PHOTO_CONTENT_TYPES.include?(blob.content_type)
      errors.add(:photos, :too_large) if blob.byte_size > MAX_PHOTO_SIZE
    end
  end
end
