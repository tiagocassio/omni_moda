# frozen_string_literal: true

class TryOnJob < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  STATUSES = %w[pending_consent queued processing completed failed expired deleted].freeze
  IMAGE_CONTENT_TYPES = %w[image/jpeg image/png image/webp].freeze
  MAX_IMAGE_SIZE = 10.megabytes

  belongs_to :branch
  belongs_to :try_on_consent
  belongs_to :conversation, optional: true
  belongs_to :product
  belongs_to :product_variant, optional: true

  has_one_attached :source_photo
  has_one_attached :result_photo

  enum :status, {
    pending_consent: "pending_consent",
    queued: "queued",
    processing: "processing",
    completed: "completed",
    failed: "failed",
    expired: "expired",
    deleted: "deleted"
  }, default: "pending_consent", validate: true

  normalizes :provider, with: ->(value) { value.to_s.strip.downcase.presence }
  normalizes :external_job_id, :error_message, with: ->(value) { value.to_s.strip.presence }

  validates :provider, presence: true
  validates :expires_at, presence: true
  validates :external_job_id, uniqueness: { scope: :tenant_id }, allow_nil: true
  validate :conversation_matches_tenant_and_branch
  validate :consent_matches_tenant_and_branch
  validate :product_matches_tenant
  validate :product_variant_matches_tenant_and_branch
  validate :photos_are_acceptable

  scope :not_deleted, -> { where.not(status: "deleted") }
  scope :due_for_purge, ->(at = Time.current) do
    not_deleted.left_joins(:try_on_consent)
      .where(
        "try_on_jobs.expires_at <= :at OR try_on_jobs.status = :expired OR try_on_consents.revoked_at IS NOT NULL",
        at: at, expired: "expired"
      )
  end
  scope :recent, -> { order(created_at: :desc, id: :desc) }

  def expired?(at = Time.current)
    status == "expired" || (expires_at.present? && expires_at <= at)
  end

  def purgeable?
    !deleted?
  end

  private

  def conversation_matches_tenant_and_branch
    return if conversation.nil? || tenant_id.nil? || branch_id.nil?
    return if conversation.tenant_id == tenant_id && conversation.branch_id == branch_id

    errors.add(:conversation, :tenant_mismatch)
  end

  def consent_matches_tenant_and_branch
    return if try_on_consent.nil? || tenant_id.nil? || branch_id.nil?
    return if try_on_consent.tenant_id == tenant_id && try_on_consent.branch_id == branch_id

    errors.add(:try_on_consent, :tenant_mismatch)
  end

  def product_matches_tenant
    return if product.nil? || tenant_id.nil?
    return if product.tenant_id == tenant_id

    errors.add(:product, :tenant_mismatch)
  end

  def product_variant_matches_tenant_and_branch
    return if product_variant.nil? || tenant_id.nil? || branch_id.nil?
    return if product_variant.tenant_id == tenant_id && product_variant.branch_id == branch_id && product_variant.product_id == product_id

    errors.add(:product_variant, :tenant_mismatch)
  end

  def photos_are_acceptable
    { source_photo: source_photo, result_photo: result_photo }.each do |attribute, attachment|
      next unless attachment.attached?
      next if attachment.blob.nil?

      blob = attachment.blob
      errors.add(attribute, :content_type_invalid) unless IMAGE_CONTENT_TYPES.include?(blob.content_type)
      errors.add(attribute, :too_large) if blob.byte_size > MAX_IMAGE_SIZE
    end
  end
end
