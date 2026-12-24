# frozen_string_literal: true

class Order < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  CHANNELS = %w[storefront whatsapp instagram admin].freeze
  STATUSES = %w[pending_payment paid fulfilled cancelled expired].freeze

  belongs_to :branch
  belongs_to :conversation, optional: true
  belongs_to :stock_reservation, optional: true
  has_many :order_items, dependent: :destroy
  has_many :pix_payments, dependent: :destroy
  has_one :pix_payment, -> { order(created_at: :desc) }, class_name: "PixPayment"

  enum :channel, { storefront: "storefront", whatsapp: "whatsapp", instagram: "instagram", admin: "admin" },
       default: "storefront", validate: true
  enum :status, {
    pending_payment: "pending_payment",
    paid: "paid",
    fulfilled: "fulfilled",
    cancelled: "cancelled",
    expired: "expired"
  }, default: "pending_payment", validate: true

  normalizes :code, with: ->(code) { code.to_s.strip.upcase.presence }
  normalizes :customer_name, :customer_contact, with: ->(value) { value.to_s.strip.presence }
  normalizes :idempotency_key, with: ->(value) { value.to_s.strip.presence }

  before_validation :assign_code, on: :create, if: -> { code.blank? }

  validates :code, presence: true, uniqueness: { scope: :tenant_id }
  validates :idempotency_key, uniqueness: { scope: :tenant_id }, length: { maximum: 255 }, allow_nil: true
  validates :customer_name, presence: true
  validates :customer_contact, presence: true
  validates :subtotal_cents, :total_cents,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :conversation_matches_tenant_and_branch
  validate :stock_reservation_matches_tenant_and_branch

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  def paid?
    paid_at.present? || status.in?(%w[paid fulfilled])
  end

  private

  def assign_code
    self.code = "ORD-#{SecureRandom.hex(4).upcase}"
  end

  def conversation_matches_tenant_and_branch
    return if conversation.nil? || tenant_id.nil? || branch_id.nil?
    return if conversation.tenant_id == tenant_id && conversation.branch_id == branch_id

    errors.add(:conversation, :tenant_mismatch)
  end

  def stock_reservation_matches_tenant_and_branch
    return if stock_reservation.nil? || tenant_id.nil? || branch_id.nil?
    return if stock_reservation.tenant_id == tenant_id && stock_reservation.branch_id == branch_id

    errors.add(:stock_reservation, :tenant_mismatch)
  end
end
