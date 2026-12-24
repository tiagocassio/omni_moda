# frozen_string_literal: true

class PaymentRoute < ApplicationRecord
  PAYMENT_METHODS = %w[pix boleto card all].freeze

  belongs_to :payment_integration

  validates :payment_method, inclusion: { in: PAYMENT_METHODS }
  validates :priority, numericality: { only_integer: true, greater_than: 0 }
  validates :enabled, inclusion: { in: [ true, false ] }
  validates :payment_method, uniqueness: { scope: :payment_integration_id }
  validate :provider_supports_payment_method
  validate :unique_enabled_priority

  scope :enabled, -> { where(enabled: true) }

  def self.ordered_for(payment_method)
    method = payment_method.to_s
    enabled
      .joins(:payment_integration)
      .merge(PaymentIntegration.active)
      .where(payment_method: [ method, "all" ])
      .order(Arel.sql("CASE WHEN payment_routes.payment_method = 'all' THEN 1 ELSE 0 END"), :priority, :id)
  end

  private

  def provider_supports_payment_method
    return if payment_integration.nil? || payment_method.blank?
    return if payment_method == "all"

    provider = payment_integration.provider
    return if Payments::Providers::Registry.supports?(provider, payment_method)

    errors.add(:payment_method, :unsupported_for_provider)
  end

  def unique_enabled_priority
    return unless enabled? && payment_method.present? && priority.present?

    scope = self.class.where(payment_method: payment_method, priority: priority, enabled: true)
    scope = scope.where.not(id: id) if persisted?
    errors.add(:priority, :taken) if scope.exists?
  end
end
