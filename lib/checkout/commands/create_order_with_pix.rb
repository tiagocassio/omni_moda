# frozen_string_literal: true

module Checkout
  module Commands
    class CreateOrderWithPix < ApplicationCommand
      Result = Data.define(:success, :order, :pix_payment, :reservation, :error) do
        def payment
          pix_payment
        end
      end

      def initialize(product_variant: nil, variant: nil, tenant: nil, branch: nil, conversation: nil,
                     stock_reservation: nil, reservation: nil, quantity: 1, customer_name: nil,
                     customer_contact: nil, channel: "storefront", metadata: {}, pix_provider: nil,
                     idempotency_key: nil)
        @product_variant = product_variant || variant
        @tenant = tenant || conversation&.tenant || @product_variant&.tenant || Current.tenant
        @branch = branch || conversation&.branch || @product_variant&.branch || Current.branch
        @conversation = conversation
        @reservation = stock_reservation || reservation
        @quantity = Integer(quantity, exception: false) || 1
        @customer_name = customer_name.to_s.strip.presence
        @customer_contact = customer_contact.to_s.strip.presence
        @channel = channel.to_s.presence || "storefront"
        @metadata = metadata.to_h.deep_stringify_keys
        @pix_provider = pix_provider
        @idempotency_key = normalize_idempotency_key(idempotency_key)
        @reconcile_attempt_ids = []
      end

      def call
        return failure("tenant is required") if @tenant.nil?

        @idempotency_key ||= "reservation:#{@reservation.id}" if @reservation&.id.present?
        existing = find_existing_order_result
        return existing if existing

        result = nil
        write_transaction do
          result = create_order
        end
        enqueue_reconciliation_jobs
        result
      rescue ActiveRecord::RecordNotUnique => e
        if OmniModa::PgUniqueConstraint.match?(e, "index_orders_on_tenant_id_and_idempotency_key")
          existing = find_existing_order_result
          return existing if existing
        end

        Result.new(success: false, order: nil, pix_payment: nil, reservation: @reservation, error: e.message)
      rescue ActiveRecord::RecordInvalid => e
        if idempotency_key_conflict?(e.record)
          existing = find_existing_order_result
          return existing if existing
        end

        Result.new(success: false, order: nil, pix_payment: nil, reservation: @reservation, error: e.message)
      rescue ActiveRecord::StatementInvalid => e
        Result.new(success: false, order: nil, pix_payment: nil, reservation: @reservation, error: e.message)
      end

      private

      def create_order
        reservation, variant = resolve_reservation_and_variant
        return failure(reservation) if reservation.is_a?(String)

        @branch ||= variant.branch
        customer_name = @customer_name || @conversation&.display_name
        customer_contact = @customer_contact || @conversation&.external_user_id || customer_name
        return failure("customer name and contact are required") if customer_name.blank? || customer_contact.blank?

        quantity = reservation ? reservation.quantity : @quantity
        return failure("quantity must be greater than zero") if quantity <= 0

        if reservation.nil?
          reservation_result = create_reservation(variant, customer_contact, quantity)
          return failure(reservation_result.error) unless reservation_result.success

          reservation = reservation_result.reservation
        end

        unit_price = variant.price_cents.to_i
        total_cents = unit_price * quantity
        order = build_order(reservation, customer_name, customer_contact, total_cents)
        order.save!

        OrderItem.create!(
          tenant: @tenant, branch: variant.branch, order: order, product_variant: variant,
          sku_snapshot: variant.sku, title_snapshot: variant.product.name, quantity: quantity,
          unit_price_cents: unit_price, total_price_cents: total_cents
        )

        convert_reservation(reservation, order)
        payment_result = create_pix_payment(order)
        return failure(payment_result) if payment_result.is_a?(String)

        order.update!(metadata: order.metadata.merge("pix_payment_id" => payment_result.id))
        record_created_event(order, payment_result)
        Result.new(success: true, order: order, pix_payment: payment_result, reservation: reservation, error: nil)
      end

      def resolve_reservation_and_variant
        if @reservation
          reservation = StockReservation.lock.find_by(id: @reservation.id)
          return [ "stock reservation not found", nil ] if reservation.nil?
          return [ "stock reservation is not active", nil ] unless reservation.active?
          return [ "stock reservation expired", nil ] if reservation.expires_at <= Time.current

          variant = reservation.product_variant
          if @product_variant && @product_variant.id != variant.id
            return [ "product variant does not match reservation", nil ]
          end

          [ reservation, variant ]
        else
          return [ "product variant is required", nil ] if @product_variant.nil?

          variant = ProductVariant.lock.find_by(id: @product_variant.id)
          return [ "product variant not found", nil ] if variant.nil? || variant.tenant_id != @tenant.id

          [ nil, variant ]
        end
      end

      def create_reservation(variant, customer_contact, quantity)
        CommandBus.dispatch(
          Inventory::Commands::CreateReservation,
          product_variant: variant,
          tenant: @tenant,
          branch: @branch,
          conversation: @conversation,
          external_customer_reference: customer_contact,
          quantity: quantity,
          metadata: @metadata
        )
      end

      def build_order(reservation, customer_name, customer_contact, total_cents)
        Order.new(
          tenant: @tenant,
          branch: @branch,
          conversation: @conversation,
          stock_reservation: reservation,
          code: "ORD-#{SecureRandom.hex(4).upcase}",
          idempotency_key: @idempotency_key,
          customer_name: customer_name,
          customer_contact: customer_contact,
          channel: @channel,
          status: "pending_payment",
          subtotal_cents: total_cents,
          total_cents: total_cents,
          metadata: @metadata
        )
      end

      def convert_reservation(reservation, order)
        return unless reservation

        reservation.update!(
          status: "converted",
          metadata: reservation.metadata.merge("order_id" => order.id)
        )
      end

      def create_pix_payment(order)
        existing = PixPayment.find_by(order_id: order.id)
        return existing if existing

        provider = Payments::PixProvider.for(tenant: @tenant, branch: @branch, provider: @pix_provider)
        expires_at = order.stock_reservation&.expires_at
        result = provider.create_payment(order: order, expires_at: expires_at)
        return result.error.presence || "pix provider failed" unless result.success

        payment = PixPayment.create!(
          tenant: @tenant,
          branch: @branch,
          order: order,
          provider: result.provider,
          external_reference: result.external_reference,
          transaction_id: result.transaction_id,
          qr_code_payload: result.qr_code_payload,
          status: "pending",
          amount_cents: order.total_cents,
          expires_at: result.expires_at,
          raw_payload: result.raw_payload
        )
        link_successful_attempt(order, payment)
        payment
      rescue Payments::PixProvider::Error => e
        record_reconcile_attempt(order)
        e.message
      end

      def link_successful_attempt(order, payment)
        attempt = PaymentAttempt.where(order_id: order.id, status: "succeeded").order(:started_at, :id).last
        attempt&.update!(pix_payment_id: payment.id)
      end

      def record_reconcile_attempt(order)
        attempt = PaymentAttempt.where(order_id: order.id, status: "unknown").order(:started_at, :id).last
        @reconcile_attempt_ids << attempt.id if attempt
      end

      def enqueue_reconciliation_jobs
        @reconcile_attempt_ids.uniq.each do |attempt_id|
          Payments::ReconcileAttemptJob.perform_later(tenant_id: @tenant.id, attempt_id: attempt_id)
        end
      end

      def failure(message)
        Result.new(success: false, order: nil, pix_payment: nil, reservation: @reservation, error: message)
      end

      def find_existing_order_result
        return nil if @idempotency_key.blank?

        order = Order.where(tenant_id: @tenant.id, idempotency_key: @idempotency_key)
          .includes(:pix_payment, :stock_reservation)
          .first
        return nil if order.nil?

        payment = order.pix_payment
        return failure("existing order is missing a pix payment") if payment.nil?

        Result.new(success: true, order: order, pix_payment: payment, reservation: order.stock_reservation, error: nil)
      end

      def normalize_idempotency_key(value)
        key = value.to_s.strip.presence
        return nil if key.nil?
        return key if key.bytesize <= 255

        Digest::SHA256.hexdigest(key)
      end

      def idempotency_key_conflict?(record)
        record.is_a?(Order) && record.errors.of_kind?(:idempotency_key, :taken)
      end

      def record_created_event(order, payment)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::ORDER_CREATED_EVENT,
          aggregate_type: "Order",
          aggregate_id: order.id,
          payload: {
            order_id: order.id,
            branch_id: order.branch_id,
            conversation_id: order.conversation_id,
            stock_reservation_id: order.stock_reservation_id,
            code: order.code,
            channel: order.channel,
            status: order.status,
            customer_name: order.customer_name,
            subtotal_cents: order.subtotal_cents,
            total_cents: order.total_cents,
            pix_payment_id: payment.id,
            external_reference: payment.external_reference
          }.compact,
          branch_id: order.branch_id
        )
      end
    end
  end
end
