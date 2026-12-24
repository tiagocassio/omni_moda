# frozen_string_literal: true

module Webhooks
  module Payments
    class PixController < Webhooks::BaseController
      UUID_PATTERN = /\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i

      def create
        raw_body = request.raw_post.to_s
        tenant = Tenant.find_by(slug: request.path_parameters[:store_slug].to_s.strip.downcase)
        return head :not_found if tenant.nil?

        unless ::Payments::PixProvider.webhook_authorized?(
          tenant: tenant,
          raw_body: raw_body,
          headers: request.headers,
          params: request.query_parameters
        )
          return head :forbidden
        end

        payload = parsed_payload
        return head :bad_request unless payload.is_a?(Hash)

        event = payload["event"].to_s.presence
        status = (payload["status"] || payload.dig("payment", "status")).to_s.presence
        if (event.present? || status.present?) && !::Payments::PixProvider.paid_webhook_payload?(payload)
          return head :ok
        end

        reference = ::Payments::PixProvider.payment_reference_from(payload)
        txid = ::Payments::PixProvider.payment_txid_from(payload)
        order_id = ::Payments::PixProvider.payment_order_id_from(payload)
        return head :bad_request if reference.blank? && txid.blank? && order_id.blank?

        payment = find_payment(tenant, reference, txid, order_id)
        return head :not_found if payment.nil?
        return head :ok if payment.paid?
        return head :ok unless claim_webhook_delivery(tenant, payment, event || status || "paid")

        Checkout::ConfirmPixPaymentJob.perform_later(
          tenant_id: tenant.id,
          pix_payment_id: payment.id,
          external_reference: reference,
          txid: txid,
          payload: payload
        )
        head :ok
      end

      private

      def find_payment(tenant, reference, txid, order_id)
        OmniModa::TenantContext.with(tenant, scope: "tenant") do
          scope = PixPayment.all
          payment = scope.find_by(external_reference: reference) if reference.present?
          payment ||= scope.find_by(txid: txid) if txid.present?
          payment ||= scope.find_by(id: reference) if reference.present? && UUID_PATTERN.match?(reference)
          payment ||= scope.where(order_id: order_id).order(created_at: :desc).first if order_id.present? && UUID_PATTERN.match?(order_id)
          payment
        end
      end

      def claim_webhook_delivery(tenant, payment, fallback_key)
        webhook_id = request.headers["X-Webhook-Id"].to_s.strip.presence || "#{payment.id}:#{fallback_key}"
        key = "payments:pix:webhook:#{tenant.id}:#{webhook_id}"
        Rails.cache.write(key, true, unless_exist: true, expires_in: 24.hours)
      end
    end
  end
end
