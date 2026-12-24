class Conversation < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  CHANNELS = %w[instagram whatsapp].freeze
  STATUSES = %w[open pending handoff_requested closed].freeze

  belongs_to :branch
  belongs_to :product, optional: true
  belongs_to :product_variant, optional: true
  has_many :messages, dependent: :destroy

  enum :channel, { instagram: "instagram", whatsapp: "whatsapp" },
       default: "whatsapp", validate: true
  enum :status, {
    open: "open",
    pending: "pending",
    handoff_requested: "handoff_requested",
    closed: "closed"
  }, default: "open", validate: true

  normalizes :external_thread_id, :contact_external_id, :contact_name, :ig_media_id,
             with: ->(value) { value.to_s.strip.presence }
  normalizes :last_message_preview, with: ->(value) { value.to_s.strip.presence }

  validates :external_thread_id, :contact_external_id, presence: true
  validates :external_thread_id, uniqueness: { scope: %i[tenant_id branch_id channel] }
  validates :unread_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :product_belongs_to_tenant
  validate :product_variant_belongs_to_tenant_and_branch

  scope :recent, -> { order(last_message_at: :desc, id: :desc) }

  def display_name
    contact_name.presence || contact_external_id
  end

  def sku
    product_variant&.sku
  end

  private

  def product_belongs_to_tenant
    return if product.nil? || tenant_id.nil?
    return if product.tenant_id == tenant_id

    errors.add(:product, :tenant_mismatch)
  end

  def product_variant_belongs_to_tenant_and_branch
    return if product_variant.nil? || tenant_id.nil? || branch_id.nil?
    return if product_variant.tenant_id == tenant_id && product_variant.branch_id == branch_id

    errors.add(:product_variant, :tenant_mismatch)
  end
end
