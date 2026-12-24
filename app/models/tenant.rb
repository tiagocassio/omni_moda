class Tenant < ApplicationRecord
  # Which WhatsApp driver the tenant uses: self-hosted WuzAPI or Meta Cloud API.
  enum :whatsapp_driver, { wuzapi: "wuzapi", meta_cloud: "meta_cloud" },
       default: "wuzapi", validate: true

  has_many :memberships, dependent: :destroy
  has_many :users, through: :memberships
  has_many :products, dependent: :destroy
  has_many :social_posts, dependent: :destroy

  normalizes :slug, with: ->(slug) { slug.to_s.strip.downcase }
  normalizes :whatsapp_phone, with: ->(phone) { phone.to_s.gsub(/\D/, "").presence }
  normalizes :instagram_handle, with: ->(handle) { handle.to_s.strip.delete_prefix("@").downcase.presence }
  normalizes :ig_user_id, with: ->(value) { value.to_s.strip.presence }

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: true,
                   format: { with: /\A[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\z/ }

  # Credentials are encrypted at rest through Active Record Encryption.
  encrypts :instagram_access_token
  encrypts :instagram_app_secret
  encrypts :instagram_webhook_verify_token
  encrypts :whatsapp_access_token
  encrypts :whatsapp_webhook_secret
  encrypts :payment_api_key
  encrypts :payment_webhook_secret
end
