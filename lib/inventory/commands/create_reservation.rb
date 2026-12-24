# frozen_string_literal: true

module Inventory
  module Commands
    class CreateReservation < ApplicationCommand
      Result = Data.define(:success, :reservation, :error)

      DEFAULT_TTL_MINUTES = 15

      def initialize(product_variant: nil, variant: nil, tenant: nil, branch: nil, conversation: nil,
                     external_customer_reference: nil, quantity: 1, ttl_minutes: nil, expires_at: nil, metadata: {})
        @product_variant = product_variant || variant
        @tenant = tenant || @product_variant&.tenant || Current.tenant
        @branch = branch || @product_variant&.branch || Current.branch
        @conversation = conversation
        @external_customer_reference = (external_customer_reference.presence || conversation&.external_user_id).to_s.strip.presence
        @quantity = Integer(quantity, exception: false)
        @ttl_minutes = (ttl_minutes || ENV.fetch("RESERVATION_TTL_MINUTES", DEFAULT_TTL_MINUTES)).to_i
        @expires_at = (expires_at || Time.current + @ttl_minutes.minutes)
        @metadata = metadata.to_h.deep_stringify_keys
      end

      def call
        validation_error = validate_inputs
        return Result.new(success: false, reservation: nil, error: validation_error) if validation_error

        result = nil

        write_transaction do
          result = create_locked_reservation
        end

        result
      rescue ActiveRecord::RecordInvalid, ActiveRecord::StatementInvalid => e
        Result.new(success: false, reservation: nil, error: e.message)
      end

      private

      def validate_inputs
        return "product variant is required" if @product_variant.nil?
        return "tenant is required" if @tenant.nil?
        return "quantity must be greater than zero" if @quantity.nil? || @quantity <= 0
        return "external customer reference is required" if @external_customer_reference.blank?

        nil
      end

      def create_locked_reservation
        variant = ProductVariant.lock.find_by(id: @product_variant.id)
        return failure("product variant not found") if variant.nil? || variant.tenant_id != @tenant.id

        branch = @branch || variant.branch
        return failure("branch does not match the product variant branch") unless branch_matches?(branch, variant)

        available = variant.stock_total - variant.stock_reserved
        if available < @quantity
          return failure("insufficient stock for #{variant.sku} (available: #{available})")
        end

        variant.update!(stock_reserved: variant.stock_reserved + @quantity)
        reservation = build_reservation(variant, branch)
        reservation.save!

        record_created_event(reservation, variant)
        Result.new(success: true, reservation: reservation, error: nil)
      end

      def branch_matches?(branch, variant)
        branch.present? && branch.id == variant.branch_id
      end

      def build_reservation(variant, branch)
        StockReservation.new(
          tenant: @tenant,
          branch: branch,
          product_variant: variant,
          conversation: @conversation,
          external_customer_reference: @external_customer_reference,
          quantity: @quantity,
          status: "active",
          expires_at: @expires_at,
          metadata: @metadata
        )
      end

      def failure(message)
        Result.new(success: false, reservation: nil, error: message)
      end

      def record_created_event(reservation, variant)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::RESERVATION_CREATED_EVENT,
          aggregate_type: "StockReservation",
          aggregate_id: reservation.id,
          payload: {
            reservation_id: reservation.id,
            branch_id: reservation.branch_id,
            product_variant_id: variant.id,
            product_id: variant.product_id,
            sku: variant.sku,
            quantity: reservation.quantity,
            external_customer_reference: reservation.external_customer_reference,
            conversation_id: reservation.conversation_id,
            expires_at: reservation.expires_at&.iso8601
          }.compact,
          branch_id: reservation.branch_id
        )
      end
    end
  end
end
