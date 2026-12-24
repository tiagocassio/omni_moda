# frozen_string_literal: true

class PaymentIntegration < ApplicationRecord
  include CredentialRedaction

  has_many :payment_routes, dependent: :restrict_with_error
  has_many :payment_attempts, dependent: :nullify

  encrypts :credentials

  normalizes :provider, with: ->(value) { value.to_s.strip.downcase.presence }
  validates :provider, presence: true, uniqueness: true
  validates :active, inclusion: { in: [ true, false ] }
  validate :provider_is_supported

  scope :active, -> { where(active: true) }

  def credentials
    raw = super
    return {} if raw.blank?

    parsed = JSON.parse(raw)
    parsed.is_a?(Hash) ? parsed.deep_stringify_keys : {}
  rescue JSON::ParserError
    {}
  end

  def credentials=(value)
    serialized = value.respond_to?(:to_h) ? value.to_h.deep_stringify_keys.to_json : value.to_s
    super(serialized)
  end

  def credential(name)
    credentials[name.to_s].presence
  end

  def settings_data
    settings.is_a?(Hash) ? settings.deep_stringify_keys : {}
  end

  private

  def provider_is_supported
    return if provider.blank? || Payments::Providers::Registry.provider?(provider)

    errors.add(:provider, :inclusion)
  end
end
