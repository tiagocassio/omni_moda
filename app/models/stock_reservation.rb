# frozen_string_literal: true

class StockReservation < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  STATUSES = %w[active converted expired cancelled].freeze

  belongs_to :branch
  belongs_to :product_variant
  belongs_to :conversation, optional: true
  has_many :orders, dependent: :nullify

  enum :status, { active: "active", converted: "converted", expired: "expired", cancelled: "cancelled" },
       default: "active", validate: true

  normalizes :external_customer_reference, with: ->(value) { value.to_s.strip.presence }

  validates :external_customer_reference, presence: true
  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :expires_at, presence: true
  validate :product_variant_matches_tenant_and_branch
  validate :conversation_matches_tenant_and_branch

  scope :due_for_expiration, ->(at = Time.current) { active.where("expires_at <= ?", at) }

  def active_at?(time = Time.current)
    active? && expires_at.present? && expires_at > time
  end

  private

  def product_variant_matches_tenant_and_branch
    return if product_variant.nil? || tenant_id.nil? || branch_id.nil?
    return if product_variant.tenant_id == tenant_id && product_variant.branch_id == branch_id

    errors.add(:product_variant, :tenant_mismatch)
  end

  def conversation_matches_tenant_and_branch
    return if conversation.nil? || tenant_id.nil? || branch_id.nil?
    return if conversation.tenant_id == tenant_id && conversation.branch_id == branch_id

    errors.add(:conversation, :tenant_mismatch)
  end
end
