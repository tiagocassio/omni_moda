# frozen_string_literal: true

class TryOnConsent < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  CHANNELS = %w[instagram whatsapp storefront].freeze

  belongs_to :branch
  belongs_to :conversation, optional: true
  has_many :try_on_jobs, dependent: :restrict_with_error

  enum :channel, { instagram: "instagram", whatsapp: "whatsapp", storefront: "storefront" },
       default: "storefront", validate: true

  normalizes :external_user_id, :consent_version, :ip_hash, :user_agent_hash,
             with: ->(value) { value.to_s.strip.presence }

  validates :external_user_id, presence: true
  validates :consent_version, presence: true
  validates :granted_at, presence: true
  validate :conversation_matches_tenant_and_branch

  scope :active, ->(at = Time.current) do
    where(revoked_at: nil)
      .where.not(granted_at: nil)
      .where("try_on_consents.expires_at IS NULL OR try_on_consents.expires_at > ?", at)
  end

  scope :recent, -> { order(granted_at: :desc, created_at: :desc, id: :desc) }

  def active?(at = Time.current)
    granted_at.present? && revoked_at.nil? && (expires_at.nil? || expires_at > at)
  end

  def revoked?
    revoked_at.present?
  end

  def expired?(at = Time.current)
    expires_at.present? && expires_at <= at
  end

  private

  def conversation_matches_tenant_and_branch
    return if conversation.nil? || tenant_id.nil? || branch_id.nil?
    return if conversation.tenant_id == tenant_id && conversation.branch_id == branch_id

    errors.add(:conversation, :tenant_mismatch)
  end
end
