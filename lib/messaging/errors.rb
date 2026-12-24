# frozen_string_literal: true

module Messaging
  module Errors
    class DeliveryError < StandardError; end
    class InvalidAdapterError < ArgumentError; end
  end
end
