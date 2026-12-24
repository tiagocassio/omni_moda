# frozen_string_literal: true

module Inventory
  module Commands
    class ReleaseExpiredReservations < ApplicationCommand
      Result = Data.define(:success, :released_count, :reservations, :errors) do
        def expired_count
          released_count
        end
      end

      def initialize(tenant: nil, now: Time.current, limit: nil)
        @tenant = tenant
        @now = now
        @limit = limit
      end

      def call
        if @tenant
          process_for(@tenant)
        elsif OmniModa::TenantContext.current && Current.tenant
          process_for(Current.tenant)
        else
          process_all_tenants
        end
      end

      def process_all_tenants
        total = 0
        all_reservations = []
        all_errors = []

        Tenant.find_each do |tenant|
          result = OmniModa::TenantContext.with(tenant, scope: "tenant") { process_under_context(tenant) }
          total += result.released_count
          all_reservations.concat(result.reservations)
          all_errors.concat(result.errors)
        end

        Result.new(success: true, released_count: total, reservations: all_reservations, errors: all_errors)
      end

      private

      def process_for(tenant)
        if OmniModa::TenantContext.current && Current.tenant&.id == tenant.id
          process_under_context(tenant)
        else
          OmniModa::TenantContext.with(tenant, scope: "tenant") { process_under_context(tenant) }
        end
      end

      def process_under_context(tenant)
        @tenant = tenant
        released = []
        errors = []

        write_transaction do
          reservations = due_reservations.to_a
          reservations.each do |reservation|
            result = release_reservation(reservation)
            if result[:success]
              released << reservation
            else
              errors << result[:error]
            end
          end
        end

        Result.new(success: true, released_count: released.size, reservations: released, errors: errors)
      end

      def due_reservations
        scope = StockReservation.due_for_expiration(@now).order(:id).lock
        scope = scope.limit(@limit) if @limit
        scope
      end

      def release_reservation(reservation)
        variant = ProductVariant.lock.find_by(id: reservation.product_variant_id)
        return { success: false, error: "variant not found for reservation #{reservation.id}" } if variant.nil?

        new_reserved = [ variant.stock_reserved - reservation.quantity, 0 ].max
        variant.update!(stock_reserved: new_reserved)
        reservation.update!(status: "expired", released_at: Time.current)
        record_expired_event(reservation, variant)
        { success: true }
      rescue ActiveRecord::RecordInvalid, ActiveRecord::StatementInvalid => e
        { success: false, error: e.message }
      end

      def record_expired_event(reservation, variant)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::RESERVATION_EXPIRED_EVENT,
          aggregate_type: "StockReservation",
          aggregate_id: reservation.id,
          payload: {
            reservation_id: reservation.id,
            branch_id: reservation.branch_id,
            product_variant_id: variant.id,
            sku: variant.sku,
            quantity: reservation.quantity,
            status: reservation.status,
            released_at: reservation.released_at&.iso8601
          }.compact,
          branch_id: reservation.branch_id
        )
      end
    end
  end
end
