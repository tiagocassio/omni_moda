# frozen_string_literal: true

class Branch < ApplicationRecord
  include TenantScoped
  include CredentialRedaction

  belongs_to :tenant
  has_many :membership_branches, dependent: :destroy
  has_many :memberships, through: :membership_branches
  has_many :product_variants, dependent: :restrict_with_error
  has_many :social_posts, dependent: :restrict_with_error
  has_many :conversations, dependent: :restrict_with_error
  has_many :messages, dependent: :restrict_with_error
  has_many :stock_reservations, dependent: :restrict_with_error
  has_many :orders, dependent: :restrict_with_error
  has_many :order_items, dependent: :restrict_with_error
  has_many :pix_payments, dependent: :restrict_with_error
  has_many :try_on_consents, dependent: :restrict_with_error
  has_many :try_on_jobs, dependent: :restrict_with_error

  normalizes :name, with: ->(name) { name.to_s.strip }
  normalizes :slug, with: ->(slug) { slug.to_s.strip.downcase }
  normalizes :code, with: ->(code) { code.to_s.strip.upcase.presence }
  normalizes :whatsapp_phone, with: ->(phone) { phone.to_s.gsub(/\D/, "").presence }
  normalizes :instagram_handle, with: ->(handle) { handle.to_s.strip.delete_prefix("@").downcase.presence }
  normalizes :ig_user_id, :whatsapp_phone_number_id, :wuzapi_base_url,
             with: ->(value) { value.to_s.strip.presence }

  # Branch credentials override tenant defaults for multi-branch stores.
  encrypts :whatsapp_access_token
  encrypts :whatsapp_webhook_secret
  encrypts :wuzapi_token
  encrypts :webhook_verify_token
  encrypts :instagram_access_token
  encrypts :instagram_app_secret
  encrypts :instagram_webhook_verify_token
  encrypts :payment_settings

  before_validation :assign_slug, if: -> { slug.blank? }

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: { scope: :tenant_id },
                   format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/ }
  validates :code, uniqueness: { scope: :tenant_id }, allow_nil: true
  validates :active, inclusion: { in: [ true, false ] }
  validates :is_headquarters, inclusion: { in: [ true, false ] }

  scope :active, -> { where(active: true) }
  scope :headquarters, -> { where(is_headquarters: true) }

  def headquarters?
    is_headquarters?
  end

  def payment_settings
    raw = super
    return {} if raw.blank?

    parsed = JSON.parse(raw)
    parsed.is_a?(Hash) ? parsed.deep_stringify_keys : {}
  rescue JSON::ParserError
    {}
  end

  def payment_settings=(value)
    serialized = value.respond_to?(:to_h) ? value.to_h.deep_stringify_keys.to_json : value.to_s
    super(serialized)
  end

  private

  def assign_slug
    base = name.to_s.parameterize
    return if base.blank?

    candidate = base
    suffix = 2
    scope = Branch.where(tenant_id: tenant_id).where.not(id: id)
    while scope.exists?(slug: candidate)
      candidate = "#{base}-#{suffix}"
      suffix += 1
    end
    self.slug = candidate
  end
end
