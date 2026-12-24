# frozen_string_literal: true

module Admin::OrdersHelper
  ORDER_STATUS_BADGE_VARIANTS = {
    "pending_payment" => :warning,
    "paid" => :success,
    "fulfilled" => :info,
    "cancelled" => :neutral,
    "expired" => :error
  }.freeze

  RESERVATION_STATUS_BADGE_VARIANTS = {
    "active" => :info,
    "converted" => :success,
    "expired" => :warning,
    "cancelled" => :neutral
  }.freeze

  def order_status_variant(status)
    ORDER_STATUS_BADGE_VARIANTS.fetch(status.to_s, :neutral)
  end

  def reservation_status_variant(status)
    RESERVATION_STATUS_BADGE_VARIANTS.fetch(status.to_s, :neutral)
  end

  def order_cents_brl(cents)
    ProductVariant.format_brl(cents.to_i)
  end
end
