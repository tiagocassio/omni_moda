# frozen_string_literal: true

module TryOn
  module Errors
    class Error < StandardError
      CODES = {
        consent_required: "try_on.consent_required",
        consent_revoked: "try_on.consent_revoked",
        invalid_consent: "try_on.invalid_consent",
        invalid_request: "try_on.invalid_request",
        provider_error: "try_on.provider_error"
      }.freeze

      attr_reader :code

      def initialize(message = nil, code: nil)
        @code = code
        super(message || default_message)
      end

      def self.raise!(code, message: nil)
        raise self, message, code
      end

      private

      def default_message
        CODES.invert[code] || code.to_s
      end
    end

    class ConsentRequiredError < Error; end
    class ConsentRevokedError < Error; end
    class InvalidConsentError < Error; end
    class InvalidRequestError < Error; end
    class ProviderError < Error; end
  end
end
