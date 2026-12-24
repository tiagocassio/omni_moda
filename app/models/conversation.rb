class Conversation < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  CHANNELS = %w[instagram whatsapp].freeze
  STATUSES = %w[open handoff closed].freeze

  belongs_to :branch
  belongs_to :product, optional: true
  belongs_to :product_variant, optional: true
  has_many :messages, dependent: :destroy
  has_many :agent_runs, dependent: :destroy
  has_many :stock_reservations, dependent: :nullify
  has_many :orders, dependent: :nullify
  has_many :try_on_consents, dependent: :nullify
  has_many :try_on_jobs, dependent: :nullify

  enum :channel, { instagram: "instagram", whatsapp: "whatsapp" },
       default: "whatsapp", validate: true
  enum :status, { open: "open", handoff: "handoff", closed: "closed" },
       default: "open", validate: true

  normalizes :external_user_id, :customer_name, :instagram_media_id,
             with: ->(value) { value.to_s.strip.presence }
  normalizes :last_message_preview, with: ->(value) { value.to_s.strip.presence }

  validates :external_user_id, presence: true
  validates :external_user_id, uniqueness: { scope: %i[tenant_id channel] }
  validates :unread_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :product_belongs_to_tenant
  validate :product_variant_belongs_to_tenant_and_branch

  scope :recent, -> { order(last_message_at: :desc, id: :desc) }

  attr_accessor :projected_sku, :projected_instagram_media_id

  def display_name
    customer_name.presence || external_user_id
  end

  def sku
    product_variant&.sku.presence || projected_sku.presence || metadata_fallback("sku")
  end

  def instagram_media_id
    read_attribute(:instagram_media_id).presence || projected_instagram_media_id.presence || metadata_fallback("instagram_media_id")
  end

  def apply_inbox_projection!(unread_count:, last_message_preview:, last_message_at:, sku:, instagram_media_id:)
    @inbox_projected = true
    assign_attributes(
      unread_count: unread_count,
      last_message_preview: last_message_preview,
      last_message_at: last_message_at
    )
    self.projected_sku = sku
    self.projected_instagram_media_id = instagram_media_id
    self
  end

  private

  def metadata_fallback(key)
    return if @inbox_projected || new_record?

    messages.order(created_at: :desc, id: :desc).limit(5).pluck(:metadata)
      .filter_map { |metadata| metadata[key].presence }.first
  end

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
