# frozen_string_literal: true

module Messaging
  DeliveryResult = Data.define(:success, :external_message_id, :error)
end
