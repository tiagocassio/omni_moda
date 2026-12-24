# frozen_string_literal: true

module Inventory
  module Errors
    class Error < StandardError
      attr_reader :code

      def initialize(message = nil, code: nil)
        @code = code&.to_sym
        super(message)
      end
    end

    class InsufficientStockError < Error; end
    class InvalidReservationError < Error; end
  end
end
