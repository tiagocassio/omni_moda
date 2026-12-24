# frozen_string_literal: true

module Checkout
  module Commands
    class ConfirmPixPayment < ApplicationCommand
      Result = Data.define(:success, :order, :pix_payment, :error)

      def initialize(pix_payment: nil, payment: nil, pix_payment_id: nil, external_reference: nil,
                     transaction_id: nil, payload: {}, paid_at: nil)
        @pix_payment = pix_payment || payment
        @pix_payment_id = pix_payment_id
        @external_reference = external_reference.to_s.presence
        @transaction_id = transaction_id.to_s.presence
        @payload = payload.to_h.deep_stringify_keys
        @paid_at = paid_at
      end

      def call
        result = nil
        @should_notify = false
        write_transaction do
          result = confirm_payment
        end
        notify_conversation(result) if result&.success && @should_notify
        result
      rescue ActiveRecord::RecordInvalid, ActiveRecord::StatementInvalid => e
        Result.new(success: false, order: nil, pix_payment: @pix_payment, error: e.message)
      end

      private

      def confirm_payment
        payment = find_locked_payment
        return failure("pix payment not found") if payment.nil?

        order = Order.lock.find_by(id: payment.order_id)
        return failure("order not found", payment: payment) if order.nil?

        if payment.paid? && order.paid?
          return Result.new(success: true, order: order, pix_payment: payment, error: nil)
        end

        paid_time = @paid_at || Time.current
        if order.paid?
          payment.update!(status: "paid", paid_at: paid_time, raw_payload: merged_payload(payment, paid_time))
          return Result.new(success: true, order: order, pix_payment: payment, error: nil)
        end

        deduction_error = deduct_stock(order)
        return failure(deduction_error, payment: payment, order: order) if deduction_error

        update_reservation(order)
        payment.update!(status: "paid", paid_at: paid_time, raw_payload: merged_payload(payment, paid_time))
        order.update!(status: "paid", paid_at: paid_time)
        record_paid_event(order, payment)
        @should_notify = true

        Result.new(success: true, order: order, pix_payment: payment, error: nil)
      end

      def find_locked_payment
        scope = PixPayment.lock
        return scope.find_by(id: @pix_payment.id) if @pix_payment

        if @pix_payment_id.present?
          return scope.find_by(id: @pix_payment_id)
        end
        if @transaction_id.present?
          payment = scope.find_by(transaction_id: @transaction_id)
          return payment if payment
        end
        scope.find_by(external_reference: @external_reference) if @external_reference.present?
      end

      def deduct_stock(order)
        order.order_items.order(:id).each do |item|
          variant = ProductVariant.lock.find_by(id: item.product_variant_id)
          return "product variant not found for order item #{item.id}" if variant.nil?

          new_total = variant.stock_total - item.quantity
          new_reserved = [ variant.stock_reserved - item.quantity, 0 ].max
          if new_total.negative?
            return "insufficient stock for #{variant.sku}"
          end

          variant.update!(stock_total: new_total, stock_reserved: new_reserved)
        end
        nil
      end

      def update_reservation(order)
        reservation = order.stock_reservation
        return if reservation.nil? || reservation.converted? || reservation.cancelled? || reservation.expired?

        reservation.update!(status: "converted")
      end

      def merged_payload(payment, paid_time)
        payment.raw_payload.to_h.merge(@payload).merge("webhook_confirmed_at" => paid_time.iso8601)
      end

      def record_paid_event(order, payment)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::ORDER_PAID_EVENT,
          aggregate_type: "Order",
          aggregate_id: order.id,
          payload: {
            order_id: order.id,
            branch_id: order.branch_id,
            conversation_id: order.conversation_id,
            code: order.code,
            status: order.status,
            subtotal_cents: order.subtotal_cents,
            total_cents: order.total_cents,
            paid_at: order.paid_at&.iso8601,
            pix_payment_id: payment.id,
            external_reference: payment.external_reference,
            transaction_id: payment.transaction_id
          }.compact,
          branch_id: order.branch_id
        )
      end

      def notify_conversation(result)
        conversation = result.order.conversation
        return if conversation.nil?

        CommandBus.dispatch(
          Messaging::Commands::SendOutboundMessage,
          conversation: conversation,
          content: I18n.t("checkout.payment_confirmed.message", code: result.order.code),
          sender_name: I18n.t("checkout.payment_confirmed.sender"),
          metadata: {
            "authored_by" => "system",
            "source" => "payment",
            "order_id" => result.order.id,
            "pix_payment_id" => result.pix_payment.id
          }
        )
      rescue StandardError
        nil
      end

      def failure(message, payment: nil, order: nil)
        Result.new(success: false, order: order, pix_payment: payment, error: message)
      end
    end
  end
end
