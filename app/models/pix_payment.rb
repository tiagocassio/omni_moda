# frozen_string_literal: true

class PixPayment < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  STATUSES = %w[pending paid expired failed].freeze

  belongs_to :branch
  belongs_to :order
  has_one :winning_attempt, -> { where(status: "succeeded") }, class_name: "PaymentAttempt",
          foreign_key: :pix_payment_id, inverse_of: :pix_payment
  has_many :payment_attempts, foreign_key: :pix_payment_id, dependent: :nullify, inverse_of: :pix_payment

  enum :status, { pending: "pending", paid: "paid", expired: "expired", failed: "failed" },
       default: "pending", validate: true

  normalizes :provider, with: ->(value) { value.to_s.strip.downcase.presence }
  normalizes :external_reference, :transaction_id, with: ->(value) { value.to_s.strip.presence }

  validates :provider, presence: true
  validates :external_reference, uniqueness: { scope: :tenant_id }, allow_nil: true
  validates :amount_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :expires_at, presence: true
  validate :order_matches_tenant_and_branch
  validate :single_pending_payment_per_order

  scope :pending_or_paid, -> { where(status: %w[pending paid]) }

  def paid?
    paid_at.present? || status == "paid"
  end

  def payment_attempt
    winning_attempt
  end

  private

  def order_matches_tenant_and_branch
    return if order.nil? || tenant_id.nil? || branch_id.nil?
    return if order.tenant_id == tenant_id && order.branch_id == branch_id

    errors.add(:order, :tenant_mismatch)
  end

  def single_pending_payment_per_order
    return unless pending? && order_id.present? && tenant_id.present?

    scope = self.class.where(tenant_id: tenant_id, order_id: order_id, status: "pending")
    scope = scope.where.not(id: id) if persisted?
    errors.add(:order, :pending_payment_exists) if scope.exists?
  end
end
