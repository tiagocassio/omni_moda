# frozen_string_literal: true

module Ai
  module Tools
    class CreatePixCheckout < BaseTool
      def call
        require_tenant!
        variant = resolve_variant
        return payload(success: false, found: false, error: "product variant not found") if variant.nil?

        result = CommandBus.dispatch(
          Checkout::Commands::CreateOrderWithPix,
          product_variant: variant,
          tenant: tenant,
          branch: variant.branch,
          conversation: conversation,
          quantity: quantity,
          customer_name: options[:customer_name].presence || conversation&.display_name.presence || "AI customer",
          customer_contact: options[:customer_contact].presence || conversation&.external_user_id.presence || "ai-agent",
          channel: channel,
          idempotency_key: ai_checkout_key(variant),
          metadata: { "source" => "ai_agent", "agent_run_id" => agent_run&.id }.compact
        )

        if result.success
          payment = result.pix_payment
          payload(
            success: true,
            found: true,
            order_id: result.order.id,
            order_code: result.order.code,
            status: result.order.status,
            total_cents: result.order.total_cents,
            total_brl: ProductVariant.format_brl(result.order.total_cents),
            pix_payment_id: payment.id,
            pix_status: payment.status,
            provider: payment.provider,
            external_reference: payment.external_reference,
            transaction_id: payment.transaction_id,
            qr_code_payload: payment.qr_code_payload,
            expires_at: payment.expires_at&.iso8601,
            reservation_id: result.reservation&.id,
            sku: variant.sku
          )
        else
          payload(success: false, found: true, error: result.error, sku: variant.sku)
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

      def channel
        options[:channel].presence || conversation&.channel.presence || "admin"
      end

      def ai_checkout_key(variant)
        reference = agent_run&.id || message&.id
        return if reference.blank?

        "ai-checkout:#{reference}:#{variant.id}:#{quantity}"
      end
    end
  end
end
