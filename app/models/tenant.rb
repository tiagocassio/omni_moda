class Tenant < ApplicationRecord
  include CredentialRedaction

  attr_accessor :clear_validapay_credentials

  # Which WhatsApp driver the tenant uses: self-hosted WuzAPI or Meta Cloud API.
  enum :whatsapp_driver, { wuzapi: "wuzapi", meta_cloud: "meta_cloud" },
       default: "wuzapi", validate: true

  has_many :branches, dependent: :destroy
  has_many :memberships, dependent: :destroy
  has_many :membership_branches, through: :memberships
  has_many :users, through: :memberships
  has_many :products, dependent: :destroy
  has_many :social_posts, dependent: :destroy
  has_many :conversations, dependent: :destroy
  has_many :messages, dependent: :destroy
  has_many :agent_runs, dependent: :destroy
  has_many :agent_tool_calls, dependent: :destroy
  has_many :stock_reservations, dependent: :restrict_with_error
  has_many :orders, dependent: :restrict_with_error
  has_many :order_items, dependent: :restrict_with_error
  has_many :pix_payments, dependent: :restrict_with_error
  has_many :try_on_consents, dependent: :restrict_with_error
  has_many :try_on_jobs, dependent: :restrict_with_error

  normalizes :slug, with: ->(slug) { slug.to_s.strip.downcase }
  normalizes :whatsapp_phone, with: ->(phone) { phone.to_s.gsub(/\D/, "").presence }
  normalizes :instagram_handle, with: ->(handle) { handle.to_s.strip.delete_prefix("@").downcase.presence }
  normalizes :ig_user_id, :whatsapp_phone_number_id, :whatsapp_business_account_id,
             :wuzapi_base_url, :payment_provider, with: ->(value) { value.to_s.strip.downcase.presence }

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: true,
                   format: { with: /\A[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\z/ }
  validates :ai_agent_enabled, :ai_handoff_on_low_confidence, inclusion: { in: [ true, false ] }
  validates :payment_provider, inclusion: { in: %w[stub validapay asaas mercadopago] }, allow_nil: true

  after_create :create_headquarters_branch!

  # Credentials are encrypted at rest through Active Record Encryption.
  encrypts :instagram_access_token
  encrypts :instagram_app_secret
  encrypts :instagram_webhook_verify_token
  encrypts :whatsapp_access_token
  encrypts :whatsapp_webhook_secret
  encrypts :wuzapi_token
  encrypts :webhook_verify_token
  encrypts :payment_api_key
  encrypts :payment_webhook_secret
  encrypts :validapay_client_id
  encrypts :validapay_client_secret
  encrypts :validapay_webhook_secret

  def headquarters_branch
    branches.order(is_headquarters: :desc, id: :asc).first
  end

  private

  def create_headquarters_branch!
    return if branches.exists?(is_headquarters: true)

    OmniModa::TenantContext.with(self) do
      branches.create!(
        name: name,
        slug: slug,
        code: "HQ",
        is_headquarters: true,
        active: true,
        whatsapp_phone: whatsapp_phone,
        instagram_handle: instagram_handle
      )
    end
  end
end
