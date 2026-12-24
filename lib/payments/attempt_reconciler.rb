# frozen_string_literal: true

module Payments
  # Resolves an attempt left in the ambiguous `unknown` state (for example a read
  # timeout after the provider may already have created the charge). Providers that
  # expose a reconciliation lookup implement `reconcile_pix_charge(attempt:)`; the
  # reconciler never creates a second charge for an order that already has a payment.
  class AttemptReconciler
    def self.call(attempt:)
      new(attempt: attempt).call
    end

    def initialize(attempt:)
      @attempt = attempt
    end

    def call
      integration = @attempt.payment_integration
      return :skipped if integration.nil?

      adapter = Payments::Providers::Registry.build(
        integration: integration,
        provider: @attempt.provider,
        tenant: @attempt.tenant,
        branch: @attempt.branch
      )
      return :unsupported unless adapter.respond_to?(:reconcile_pix_charge)

      result = adapter.reconcile_pix_charge(attempt: @attempt)
      return :pending if result.nil?

      if result.success
        confirm_reconciled_result(result)
        :confirmed
      else
        @attempt.update!(
          status: "failed",
          error_code: result.error.presence || "reconciled_not_found",
          finished_at: Time.current
        )
        :failed
      end
    rescue Payments::PixProvider::Error => e
      Rails.logger.warn("payments.reconcile.failed attempt_id=#{@attempt.id} error=#{e.class.name}")
      :pending
    end

    private

    def confirm_reconciled_result(result)
      existing = PixPayment.where(order_id: @attempt.order_id).order(created_at: :desc).first
      if existing
        @attempt.update!(
          status: "failed",
          error_code: "duplicate_order_payment",
          finished_at: Time.current,
          metadata: @attempt.metadata.merge("reconciled_payment_id" => existing.id, "reconciled" => true)
        )
        return
      end

      payment = PixPayment.create!(
        tenant: @attempt.tenant,
        branch: @attempt.branch,
        order: @attempt.order,
        provider: @attempt.provider,
        external_reference: result.external_reference,
        transaction_id: result.transaction_id,
        qr_code_payload: result.qr_code_payload.to_s,
        status: "pending",
        amount_cents: result.amount_cents || @attempt.order.total_cents,
        expires_at: result.expires_at ||
          @attempt.order.stock_reservation&.expires_at || 15.minutes.from_now,
        raw_payload: result.raw_payload || {}
      )
      @attempt.update!(
        status: "succeeded",
        external_reference: result.external_reference,
        transaction_id: result.transaction_id,
        pix_payment_id: payment.id,
        finished_at: Time.current,
        metadata: @attempt.metadata.merge("reconciled" => true)
      )
    end
  end
end
