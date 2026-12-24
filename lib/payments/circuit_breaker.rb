# frozen_string_literal: true

module Payments
  class CircuitBreaker
    DEFAULT_FAILURE_THRESHOLD = 3
    DEFAULT_COOLDOWN_SECONDS = 60

    class << self
      def available?(integration_id, provider: nil)
        state = read_state(integration_id, provider: provider)
        return true if state.blank?

        opened_until = state["opened_until"].to_f
        opened_until <= Time.current.to_f
      end

      def record_failure(integration_id, provider: nil)
        key = cache_key(integration_id, provider: provider)
        state = read_state(integration_id, provider: provider) || {}
        failures = state["failures"].to_i + 1
        if failures >= failure_threshold
          state = { "failures" => failures, "opened_until" => (Time.current + cooldown_seconds).to_f }
          Rails.logger.warn("payments.circuit.opened integration_id=#{integration_id} provider=#{provider}")
        else
          state = { "failures" => failures, "opened_until" => 0.0 }
        end
        Rails.cache.write(key, state, expires_in: cooldown_seconds + 5.minutes)
      end

      def record_success(integration_id, provider: nil)
        Rails.cache.delete(cache_key(integration_id, provider: provider))
      end

      def state_for(integration_id, provider: nil)
        state = read_state(integration_id, provider: provider) || {}
        failures = state["failures"].to_i
        opened_until = state["opened_until"].to_f
        open = opened_until > Time.current.to_f
        {
          "state" => open ? "open" : "closed",
          "failures" => failures,
          "opened_until" => open ? Time.at(opened_until).utc.iso8601 : nil
        }
      end

      private

      def read_state(integration_id, provider:)
        Rails.cache.read(cache_key(integration_id, provider: provider))
      end

      def cache_key(integration_id, provider:)
        identifier = integration_id.presence || "env:#{provider}"
        "payments:circuit:#{identifier}"
      end

      def failure_threshold
        [ ENV.fetch("PAYMENT_CIRCUIT_FAILURE_THRESHOLD", DEFAULT_FAILURE_THRESHOLD).to_i, 1 ].max
      end

      def cooldown_seconds
        [ ENV.fetch("PAYMENT_CIRCUIT_COOLDOWN_SECONDS", DEFAULT_COOLDOWN_SECONDS).to_i, 1 ].max
      end
    end
  end
end
