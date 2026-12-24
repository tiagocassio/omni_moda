# frozen_string_literal: true

module Ai
  module Tools
    class CheckReservationStatus < BaseTool
      def call
        require_tenant!
        reservation = find_reservation
        return payload(success: false, found: false, error: "reservation not found") if reservation.nil?

        variant = reservation.product_variant
        remaining = reservation.expires_at ? [ (reservation.expires_at - Time.current).to_i, 0 ].max : 0
        payload(
          success: true,
          found: true,
          reservation_id: reservation.id,
          status: reservation.status,
          expired: !reservation.active_at?,
          expires_at: reservation.expires_at&.iso8601,
          remaining_seconds: remaining,
          quantity: reservation.quantity,
          sku: variant&.sku,
          product_name: variant&.product&.name,
          available_stock: variant&.available_stock,
          branch_id: reservation.branch_id
        )
      end

      private

      def find_reservation
        scope = StockReservation.where(tenant_id: tenant.id)
        reservation_id = options[:reservation_id].presence
        if reservation_id.present?
          return nil unless valid_uuid?(reservation_id)

          return scope.find_by(id: reservation_id)
        end

        if conversation.present?
          found = scope.where(conversation_id: conversation.id).order(created_at: :desc, id: :desc).first
          return found if found
        end

        reference = options[:external_customer_reference].to_s.strip.presence || conversation&.external_user_id.presence
        return scope.where(external_customer_reference: reference).order(created_at: :desc, id: :desc).first if reference

        nil
      end
    end
  end
end
