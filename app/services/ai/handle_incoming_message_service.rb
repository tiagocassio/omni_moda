# frozen_string_literal: true

module Ai
  # Extension point for automated replies and suggestions (future AI epic).
  class HandleIncomingMessageService
    Result = Data.define(:handled, :suggestion)

    def self.call(conversation:, message:)
      new(conversation: conversation, message: message).call
    end

    def initialize(conversation:, message:)
      @conversation = conversation
      @message = message
    end

    def call
      Result.new(handled: false, suggestion: nil)
    end
  end
end
