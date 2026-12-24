# frozen_string_literal: true

module Checkout
  class ConfirmPixPaymentJob < ApplicationJob
    queue_as :default

    def perform(tenant_id:, pix_payment_id: nil, payment_id: nil, external_reference: nil, transaction_id: nil, payload: {})
      tenant = Tenant.find_by(id: tenant_id)
      return if tenant.nil?

      OmniModa::TenantContext.with(tenant, scope: "tenant") do
        CommandBus.dispatch(
          Checkout::Commands::ConfirmPixPayment,
          pix_payment_id: pix_payment_id || payment_id,
          external_reference: external_reference,
          transaction_id: transaction_id,
          payload: payload
        )
      end
    end
  end
end
