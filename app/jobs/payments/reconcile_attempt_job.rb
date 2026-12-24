# frozen_string_literal: true

class Payments::ReconcileAttemptJob < ApplicationJob
  queue_as :default

  def perform(tenant_id:, attempt_id:)
    tenant = Tenant.find_by(id: tenant_id)
    return if tenant.nil?

    OmniModa::TenantContext.with(tenant, scope: "tenant") do
      attempt = PaymentAttempt.find_by(id: attempt_id)
      return if attempt.nil? || !attempt.unknown?

      outcome = Payments::AttemptReconciler.call(attempt: attempt)
      Rails.logger.info("payments.reconcile.attempt attempt_id=#{attempt.id} outcome=#{outcome}")
    end
  end
end
