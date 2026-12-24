# frozen_string_literal: true

module Payments
  class ChargeProcessor
    def self.call(payment_method:, order:, tenant:, branch:, customer: nil, expires_at: nil, amount_cents: nil,
                  provider_override: nil)
      new(
        payment_method: payment_method,
        order: order,
        tenant: tenant,
        branch: branch,
        customer: customer,
        expires_at: expires_at,
        amount_cents: amount_cents,
        provider_override: provider_override
      ).call
    end

    def initialize(payment_method:, order:, tenant:, branch:, customer: nil, expires_at: nil, amount_cents: nil,
                   provider_override: nil)
      @payment_method = payment_method.to_s.strip.downcase
      @order = order
      @tenant = tenant
      @branch = branch
      @customer = customer
      @expires_at = expires_at
      @amount_cents = amount_cents
      @provider_override = provider_override
    end

    def call
      routes = Router.ordered_routes(payment_method: @payment_method, provider_override: @provider_override)
      raise Payments::PixProvider::ConfigurationError, "No payment route configured for #{@payment_method}" if routes.empty?

      last_error = nil
      routes.each do |route|
        next unless CircuitBreaker.available?(route.integration_id, provider: route.provider)

        attempt = start_attempt(route)
        started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        begin
          adapter = Payments::Providers::Registry.build(
            integration: route.integration, provider: route.provider, tenant: @tenant, branch: @branch
          )
          result = adapter.create_pix_charge(
            order: @order,
            customer: @customer,
            expires_at: @expires_at,
            amount_cents: @amount_cents
          )
          finish_success(attempt, result, started_at)
          CircuitBreaker.record_success(route.integration_id, provider: route.provider)
          return result
        rescue Payments::PixProvider::Error => e
          status = ambiguous_error?(e) ? "unknown" : "failed"
          finish_failure(attempt, e, started_at, status: status)
          CircuitBreaker.record_failure(route.integration_id, provider: route.provider) if availability_error?(e)
          Rails.logger.warn(
            "payments.attempt.#{status} attempt_id=#{attempt.id} provider=#{route.provider} error=#{error_code_for(e)}"
          )
          last_error = e
          break unless failoverable?(e) && status != "unknown"
        end
      end

      raise last_error if last_error

      raise Payments::PixProvider::ConfigurationError, "No payment provider available for #{@payment_method}"
    end

    private

    def start_attempt(route)
      PaymentAttempt.create!(
        tenant: @tenant,
        branch: @branch,
        order: @order,
        payment_integration: route.integration,
        payment_method: @payment_method,
        provider: route.provider,
        status: "pending",
        started_at: Time.current
      )
    end

    def finish_success(attempt, result, started_at)
      attempt.update!(
        status: "succeeded",
        external_reference: result.external_reference,
        transaction_id: result.transaction_id,
        duration_milliseconds: elapsed_ms(started_at),
        finished_at: Time.current,
        metadata: { "qr_code_url_present" => result.qr_code_url.present? }
      )
    end

    def finish_failure(attempt, error, started_at, status:)
      attempt.update!(
        status: status,
        error_code: error_code_for(error),
        error_message: error.message.to_s.truncate(500),
        duration_milliseconds: elapsed_ms(started_at),
        finished_at: Time.current
      )
    end

    def elapsed_ms(started_at)
      ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round
    end

    def error_code_for(error)
      return error.code if error.respond_to?(:code) && error.code.present?

      error.class.name.demodulize.underscore
    end

    def ambiguous_error?(error)
      error.is_a?(Payments::PixProvider::ApiError) && error.ambiguous
    end

    def availability_error?(error)
      return true if error.is_a?(Payments::PixProvider::ConfigurationError)
      return true unless error.is_a?(Payments::PixProvider::ApiError)
      return true if error.status.nil?

      [ 401, 403, 408, 429 ].include?(error.status) || error.status >= 500
    end

    def failoverable?(error)
      availability_error?(error)
    end
  end
end
