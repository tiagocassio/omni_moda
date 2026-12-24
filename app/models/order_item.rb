# frozen_string_literal: true

class OrderItem < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  belongs_to :branch
  belongs_to :order
  belongs_to :product_variant

  normalizes :sku_snapshot, with: ->(value) { value.to_s.strip.upcase.presence }
  normalizes :title_snapshot, with: ->(value) { value.to_s.strip.presence }

  validates :sku_snapshot, :title_snapshot, presence: true
  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :unit_price_cents, :total_price_cents,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :order_matches_tenant_and_branch
  validate :product_variant_matches_tenant_and_branch

  private

  def order_matches_tenant_and_branch
    return if order.nil? || tenant_id.nil? || branch_id.nil?
    return if order.tenant_id == tenant_id && order.branch_id == branch_id

    errors.add(:order, :tenant_mismatch)
  end

  def product_variant_matches_tenant_and_branch
    return if product_variant.nil? || tenant_id.nil? || branch_id.nil?
    return if product_variant.tenant_id == tenant_id && product_variant.branch_id == branch_id

    errors.add(:product_variant, :tenant_mismatch)
  end
end
