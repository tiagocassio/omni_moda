# frozen_string_literal: true

module Ai
  module Errors
    class Error < StandardError
      CODES = {
        "agent_failed" => "O agente não conseguiu concluir a resposta.",
        "agent_timeout" => "O agente excedeu o tempo limite."
      }.freeze

      attr_reader :code

      def self.raise!(code)
        raise new(code)
      end

      def initialize(code = "agent_failed", message = nil)
        @code = code.to_s
        super(message.presence || CODES.fetch(@code, @code))
      end
    end

    class AgentError < Error; end
  end
end
