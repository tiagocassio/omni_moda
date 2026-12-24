# frozen_string_literal: true

module Ai
  # Entry point called by the inbound messaging command for each new customer
  # message. Delegates to the CQRS agent command and keeps the legacy Result
  # shape for callers that only inspect handled/suggestion.
  class HandleIncomingMessageService
    Result = Data.define(:handled, :suggestion, :agent_run, :message)

    def self.call(conversation:, message:, force: false)
      new(conversation: conversation, message: message, force: force).call
    end

    def initialize(conversation:, message:, force: false)
      @conversation = conversation
      @message = message
      @force = force
    end

    def call
      if @conversation.nil? || @message.nil?
        return Result.new(handled: false, suggestion: nil, agent_run: nil, message: nil)
      end

      result = CommandBus.dispatch(
        Ai::Commands::RunAgentForMessage,
        conversation: @conversation,
        message: @message,
        force: @force
      )
      Result.new(
        handled: result.handled,
        suggestion: result.success ? nil : result.error,
        agent_run: result.agent_run,
        message: result.message
      )
    end
  end
end
