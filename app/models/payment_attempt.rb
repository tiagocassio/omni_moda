# frozen_string_literal: true

class PaymentAttempt < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  STATUSES = %w[pending succeeded failed unknown].freeze
  PAYMENT_METHODS = %w[pix boleto card].freeze

  belongs_to :branch
  belongs_to :order
  belongs_to :pix_payment, optional: true, inverse_of: :payment_attempts
  belongs_to :payment_integration, optional: true

  enum :status, { pending: "pending", succeeded: "succeeded", failed: "failed", unknown: "unknown" },
       default: "pending", validate: true

  normalizes :payment_method, :provider, with: ->(value) { value.to_s.strip.downcase.presence }

  validates :payment_method, inclusion: { in: PAYMENT_METHODS }
  validates :provider, presence: true
  validates :started_at, presence: true
  validates :duration_milliseconds, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validate :order_matches_tenant_and_branch

  scope :unknown, -> { where(status: "unknown") }

  private

  def order_matches_tenant_and_branch
    return if order.nil? || tenant_id.nil? || branch_id.nil?
    return if order.tenant_id == tenant_id && order.branch_id == branch_id

    errors.add(:order, :tenant_mismatch)
  end
end
