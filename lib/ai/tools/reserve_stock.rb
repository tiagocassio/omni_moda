# frozen_string_literal: true

module Ai
  module Tools
    class ReserveStock < BaseTool
      def call
        require_tenant!
        variant = resolve_variant
        return payload(success: false, found: false, error: "product variant not found") if variant.nil?

        unless variant.product&.active?
          return payload(success: false, found: false, error: "product is not active", sku: variant.sku)
        end

        result = CommandBus.dispatch(
          Inventory::Commands::CreateReservation,
          product_variant: variant,
          tenant: tenant,
          branch: variant.branch,
          conversation: conversation,
          external_customer_reference: external_customer_reference,
          quantity: quantity,
          ttl_minutes: options[:ttl_minutes],
          metadata: { "source" => "ai_agent", "agent_run_id" => agent_run&.id }.compact
        )

        if result.success
          reservation = result.reservation
          payload(
            success: true,
            found: true,
            reservation_id: reservation.id,
            status: reservation.status,
            sku: variant.sku,
            quantity: reservation.quantity,
            expires_at: reservation.expires_at&.iso8601,
            available_stock: variant.reload.available_stock,
            branch_id: reservation.branch_id
          )
        else
          payload(
            success: false,
            found: true,
            error: result.error,
            sku: variant.sku,
            available_stock: variant.reload.available_stock
          )
        end
      end

      private

      def resolve_variant
        scope = ProductVariant.where(tenant_id: tenant.id)
        variant_id = options[:variant_id].presence || options[:product_variant_id].presence
        if variant_id.present?
          return nil unless valid_uuid?(variant_id)

          return scope.find_by(id: variant_id)
        end

        sku = options[:sku].to_s.strip.upcase.presence
        raise InvalidArgumentsError, "sku or variant_id is required" if sku.blank?

        branch_id = branch_id_option
        matches = scope.where("UPPER(sku) = ?", sku).order(created_at: :asc).to_a
        matches.find { |variant| variant.branch_id == branch_id } || matches.first
      end

      def quantity
        Integer(options[:quantity] || 1, exception: false) || 1
      end

      def external_customer_reference
        options[:external_customer_reference].to_s.strip.presence ||
          conversation&.external_user_id.presence ||
          "ai-agent"
      end
    end
  end
end
