class ProductVariant < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  belongs_to :product
  belongs_to :branch
  has_many :stock_reservations, dependent: :restrict_with_error
  has_many :order_items, dependent: :restrict_with_error
  has_many :try_on_jobs, dependent: :restrict_with_error

  normalizes :sku, with: ->(sku) { sku.to_s.strip.upcase }
  normalizes :color, :size, with: ->(value) { value.to_s.strip.presence }

  validates :sku, presence: true, uniqueness: { scope: %i[tenant_id branch_id] }
  validates :price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :stock_total, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :stock_reserved, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :reserved_within_total
  validate :product_belongs_to_tenant

  scope :in_stock, -> { where("stock_total > stock_reserved") }

  def available_stock
    stock_total - stock_reserved
  end

  def in_stock?
    available_stock.positive?
  end

  def price_brl
    self.class.format_brl(price_cents)
  end

  def self.format_brl(cents)
    ActiveSupport::NumberHelper.number_to_currency(
      cents.to_i / 100.0,
      unit: "R$", separator: ",", delimiter: ".", format: "%u %n"
    )
  end

  # Virtual attribute used by the admin form: accepts "129,90", "129.90" or 129.9.
  def price=(value)
    self.price_cents = parse_price_to_cents(value)
  end

  def price
    format("%.2f", price_cents / 100.0) if price_cents.present?
  end

  private

  def reserved_within_total
    return if stock_reserved.nil? || stock_total.nil?
    return if stock_reserved <= stock_total

    errors.add(:stock_reserved, :greater_than_stock_total)
  end

  def product_belongs_to_tenant
    return if product.nil? || tenant_id.nil?
    return if product.tenant_id == tenant_id

    errors.add(:product, :tenant_mismatch)
  end

  def parse_price_to_cents(value)
    return nil if value.blank?

    normalized = value.to_s.strip.gsub("R$", "").strip
    normalized = normalized.delete(".").tr(",", ".") if normalized.include?(",")

    cents = (BigDecimal(normalized) * 100).round
    cents.negative? ? nil : cents
  rescue ArgumentError, TypeError
    nil
  end
end
