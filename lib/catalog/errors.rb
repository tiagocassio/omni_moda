# frozen_string_literal: true

module Catalog
  module Errors
    class InvalidStockError < StandardError
      CODES = {
        invalid_value: "Stock must be an integer greater than or equal to zero"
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
