class SocialPost < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  belongs_to :product
  belongs_to :branch

  # Instagram publication formats and lifecycle states.
  enum :media_type, {
    image: "image",
    carousel: "carousel",
    reels: "reels",
    stories: "stories"
  }, default: "image", validate: true

  enum :status, {
    draft: "draft",
    creating_container: "creating_container",
    processing: "processing",
    published: "published",
    failed: "failed"
  }, default: "draft", validate: true

  normalizes :instagram_media_id, :instagram_container_id, :permalink, :highlight_category, :video_url,
             with: ->(value) { value.to_s.strip.presence }
  normalizes :caption, with: ->(value) { value.to_s.strip.presence }

  before_validation :assign_highlight_category, on: :create, if: :stories?

  validates :instagram_media_id, uniqueness: { scope: :tenant_id }, allow_nil: true
  validate :product_belongs_to_tenant

  scope :recent, -> { order(created_at: :desc) }
  # Published Stories that still need the owner's one-tap pin in the Instagram app.
  scope :pending_highlights, -> { stories.published.where(highlight_pinned_at: nil).order(published_at: :desc) }

  def pinned?
    highlight_pinned_at.present?
  end

  # Active Storage attachments selected for this publication. An empty selection
  # means "use every photo of the product".
  def selected_photo_attachments
    attachments = product.photos.attachments.sort_by(&:id)
    return attachments if photo_attachment_ids.blank?

    ids = photo_attachment_ids.map(&:to_s)
    attachments.select { |attachment| ids.include?(attachment.id.to_s) }
  end

  def photo_attachment_ids=(value)
    super(Array(value).reject(&:blank?).map(&:to_s).uniq)
  end

  private

  def assign_highlight_category
    self.highlight_category = highlight_category.presence ||
                              product&.category.presence ||
                              I18n.t("social.highlights.default_category")
  end

  def product_belongs_to_tenant
    return if product.nil? || tenant_id.nil?
    return if product.tenant_id == tenant_id

    errors.add(:product, :tenant_mismatch)
  end
end
