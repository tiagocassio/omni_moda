# frozen_string_literal: true

module Social
  module Errors
    class InvalidTransitionError < StandardError
      CODES = {
        only_stories: "Only stories can be pinned as a highlight",
        only_failed: "Only failed posts can be retried"
      }.freeze

      attr_reader :code

      def initialize(message = nil, code: nil)
        @code = code&.to_sym
        if @code
          super(CODES.fetch(@code))
        else
          @code = CODES.key(message.to_s)
          super(message)
        end
      end

      def self.raise!(code)
        raise new(code: code)
      end
    end
  end
end
