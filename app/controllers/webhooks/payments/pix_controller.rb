# frozen_string_literal: true

module Webhooks
  module Payments
    class PixController < Webhooks::BaseController
      def create
        tenant = Tenant.find_by(slug: params[:store_slug].to_s.strip.downcase)
        return head :not_found if tenant.nil?

        raw_body = request.raw_post.to_s
        unless ::Payments::PixProvider.webhook_authorized?(
          tenant: tenant,
          raw_body: raw_body,
          headers: request.headers,
          params: params
        )
          return head :forbidden
        end

        payload = parsed_payload
        return head :bad_request unless payload.is_a?(Hash)

        reference = ::Payments::PixProvider.payment_reference_from(payload)
        txid = ::Payments::PixProvider.payment_txid_from(payload)
        return head :bad_request if reference.blank? && txid.blank?

        payment = find_payment(tenant, reference, txid)
        return head :not_found if payment.nil?

        status = (payload["status"] || payload.dig("payment", "status")).to_s.presence
        if status.present? && !::Payments::PixProvider.paid_webhook_payload?(payload)
          return head :ok
        end
        return head :ok if payment.paid?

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

      def find_payment(tenant, reference, txid)
        OmniModa::TenantContext.with(tenant, scope: "tenant") do
          scope = PixPayment.all
          payment = scope.find_by(external_reference: reference) if reference.present?
          payment ||= scope.find_by(txid: txid) if txid.present?
          payment ||= scope.find_by(id: reference) if reference.present?
          payment
        end
      end
    end
  end
end
