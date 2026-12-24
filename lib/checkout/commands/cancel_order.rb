# frozen_string_literal: true

module Checkout
  module Commands
    class CancelOrder < ApplicationCommand
      Result = Data.define(:success, :order, :error)

      def initialize(order: nil, order_id: nil, reason: nil)
        @order = order
        @order_id = order_id || order&.id
        @reason = reason.to_s.strip.presence
      end

      def call
        result = nil
        write_transaction do
          result = cancel_order
        end
        result
      rescue ActiveRecord::RecordInvalid, ActiveRecord::StatementInvalid => e
        Result.new(success: false, order: @order, error: e.message)
      end

      private

      def cancel_order
        order = Order.lock.find_by(id: @order_id)
        return Result.new(success: false, order: nil, error: "order not found") if order.nil?
        return Result.new(success: true, order: order, error: nil) if order.cancelled?
        if order.paid? || order.fulfilled?
          return Result.new(success: false, order: order, error: "paid orders cannot be cancelled")
        end

        released = release_reservation(order)
        order.pix_payments.pending.each { |payment| payment.update!(status: "expired") }
        order.update!(status: "cancelled", metadata: order.metadata.merge("cancel_reason" => @reason).compact)
        record_cancelled_event(order, released)
        Result.new(success: true, order: order, error: nil)
      end

      def release_reservation(order)
        reservation = order.stock_reservation
        return nil if reservation.nil? || reservation.cancelled? || reservation.expired? || reservation.released_at.present?

        variant = ProductVariant.lock.find_by(id: reservation.product_variant_id)
        if variant
          new_reserved = [ variant.stock_reserved - reservation.quantity, 0 ].max
          variant.update!(stock_reserved: new_reserved)
        end
        reservation.update!(status: "cancelled", released_at: Time.current)
        record_released_event(reservation, variant)
        reservation
      end

      def record_released_event(reservation, variant)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::RESERVATION_RELEASED_EVENT,
          aggregate_type: "StockReservation",
          aggregate_id: reservation.id,
          payload: {
            reservation_id: reservation.id,
            branch_id: reservation.branch_id,
            product_variant_id: variant&.id,
            sku: variant&.sku,
            quantity: reservation.quantity,
            status: reservation.status,
            released_at: reservation.released_at&.iso8601
          }.compact,
          branch_id: reservation.branch_id
        )
      end

      def record_cancelled_event(order, reservation)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::ORDER_CANCELLED_EVENT,
          aggregate_type: "Order",
          aggregate_id: order.id,
          payload: {
            order_id: order.id,
            branch_id: order.branch_id,
            code: order.code,
            status: order.status,
            stock_reservation_id: order.stock_reservation_id,
            released_reservation_id: reservation&.id
          }.compact,
          branch_id: order.branch_id
        )
      end
    end
  end
end
