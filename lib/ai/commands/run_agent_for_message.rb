# frozen_string_literal: true

module Ai
  module Commands
    # Runs the bounded hybrid RAG + deterministic tool loop for one inbound
    # customer message, persists the audit trail and dispatches the grounded
    # reply through the messaging command bus.
    class RunAgentForMessage < ApplicationCommand
      Result = Data.define(
        :success, :handled, :agent_run, :conversation, :message, :response_text, :handoff, :error
      )

      DEFAULT_MAX_TURNS = 4
      DEFAULT_MAX_TOOL_CALLS = 8
      DEFAULT_TIMEOUT = 30
      DEFAULT_LOW_CONFIDENCE = 0.4
      MAX_HISTORY_MESSAGES = 10

      def initialize(conversation:, message:, force: false)
        @conversation = conversation
        @message = message
        @force = force
      end

      def call
        return skipped_result("missing_conversation") if @conversation.nil? || @message.nil?

        tenant = @conversation.tenant
        return skipped_result("ai_disabled") unless tenant.ai_agent_enabled
        return skipped_result("handoff") if @conversation.handoff? && !@force

        started_at = monotonic
        run = create_run!
        outcome = execute_loop(run, started_at)
        finalize_success(run, outcome, started_at)
      rescue StandardError => e
        finalize_failure(run, e, started_at) if run
        Result.new(
          success: false,
          handled: false,
          agent_run: run,
          conversation: @conversation,
          message: nil,
          response_text: nil,
          handoff: false,
          error: sanitize_error(e)
        )
      end

      private

      def skipped_result(reason)
        Result.new(
          success: true,
          handled: false,
          agent_run: nil,
          conversation: @conversation,
          message: nil,
          response_text: nil,
          handoff: false,
          error: reason
        )
      end

      def create_run!
        run = nil
        write_transaction do
          run = AgentRun.create!(
            tenant: @conversation.tenant,
            branch: @conversation.branch,
            conversation: @conversation,
            inbound_message: @message,
            status: "queued",
            metadata: { "trigger" => "inbound_message" }
          )
          run.update!(status: "running")
        end
        run
      end

      def execute_loop(run, started_at)
        @run_metrics = { prompt_tokens: 0, completion_tokens: 0, tool_calls_count: 0, model_name: nil }
        max_turns = env_integer("AI_MAX_TURNS", DEFAULT_MAX_TURNS)
        max_tool_calls = env_integer("AI_MAX_TOOL_CALLS", DEFAULT_MAX_TOOL_CALLS)
        timeout = env_float("AI_AGENT_TIMEOUT_SECONDS", DEFAULT_TIMEOUT)
        deadline = started_at + timeout
        messages = build_messages
        tool_messages = []
        tokens = { prompt: 0, completion: 0 }
        model_name = nil
        tool_calls_count = 0
        handoff = false
        final_text = nil
        turns = 0

        while turns < max_turns
          raise Ai::ChatClient::TimeoutError, "agent timed out after #{timeout}s" if monotonic >= deadline

          remaining = [ deadline - monotonic, 0.1 ].max
          response = Ai::ChatClient.call(
            system_prompt: system_prompt,
            messages: messages,
            tools: Ai::Tools::Registry.definitions,
            timeout: remaining
          )
          tokens[:prompt] += response.prompt_tokens.to_i
          tokens[:completion] += response.completion_tokens.to_i
          @run_metrics[:prompt_tokens] = tokens[:prompt]
          @run_metrics[:completion_tokens] = tokens[:completion]
          model_name = response.model if response.model.present?
          @run_metrics[:model_name] = model_name if model_name.present?
          turns += 1

          if low_confidence?(response, tenant: run.tenant)
            tool_result = execute_tool(
              run,
              "request_human_handoff",
              { "reason" => I18n.t("ai.handoff.default_reason") },
              messages,
              tool_messages
            )
            tool_calls_count += 1
            @run_metrics[:tool_calls_count] = tool_calls_count
            handoff = true
            final_text = I18n.t("ai.responses.handoff")
            break if tool_result
            next
          end

          if response.tool_calls?
            if tool_calls_count + response.tool_calls.size > max_tool_calls
              raise Ai::Errors::AgentError, "agent exceeded maximum tool calls (#{max_tool_calls})"
            end

            messages << { role: "assistant", content: response.content, tool_calls: response.tool_calls }
            response.tool_calls.each do |tool_call|
              name = (tool_call["name"] || tool_call[:name]).to_s
              arguments = (tool_call["arguments"] || tool_call[:arguments] || {}).to_h
              tool_result = execute_tool(run, name, arguments, messages, tool_messages)
              tool_calls_count += 1
              @run_metrics[:tool_calls_count] = tool_calls_count
              handoff = true if name == "request_human_handoff" && tool_result.present?
            end
            next
          end

          text = response.content.to_s.strip
          raise Ai::Errors::AgentError, "agent returned an empty response" if text.blank?

          final_text = text
          break
        end

        raise Ai::Errors::AgentError, "agent exceeded maximum turns (#{max_turns})" if final_text.blank?

        grounded_text = Ai::GroundingGuard.ensure_grounded(final_text, tool_messages)
        outbound = deliver_outbound(run, grounded_text, tool_calls_count)

        {
          response_text: outbound.content,
          outbound_message: outbound,
          model_name: model_name,
          prompt_tokens: tokens[:prompt],
          completion_tokens: tokens[:completion],
          tool_calls_count: tool_calls_count,
          handoff: handoff,
          tool_messages: tool_messages
        }
      end

      def execute_tool(run, name, arguments, messages, tool_messages)
        started_at = monotonic
        status = "ok"
        error_message = nil
        result = nil
        tool_call_id = SecureRandom.uuid
        arguments_hash = arguments.to_h.deep_stringify_keys
        context = {
          tenant: run.tenant,
          branch: run.branch,
          conversation: @conversation,
          message: @message,
          agent_run: run
        }

        begin
          result = Ai::Tools::Registry.call(name, arguments_hash, context: context)
        rescue StandardError => e
          status = "error"
          error_message = sanitize_error(e)
          result = { "error" => error_message }
        end

        duration_milliseconds = elapsed_ms(started_at)
        write_transaction do
          AgentToolCall.create!(
            tenant: run.tenant,
            branch: run.branch,
            agent_run: run,
            tool_name: name,
            arguments_json: arguments_hash,
            result_json: json_safe(result),
            duration_milliseconds: duration_milliseconds,
            status: status
          )
        end

        tool_message = {
          role: "tool",
          name: name,
          tool_call_id: tool_call_id,
          content: JSON.generate(json_safe(result))
        }
        messages << tool_message
        tool_messages << tool_message
        status == "ok" ? result : nil
      end

      def low_confidence?(response, tenant:)
        return false unless response.respond_to?(:confidence)
        return false if response.confidence.nil?
        return false if response.tool_calls?
        return false unless tenant.ai_handoff_on_low_confidence

        response.confidence.to_f < env_float("AI_LOW_CONFIDENCE_THRESHOLD", DEFAULT_LOW_CONFIDENCE)
      end

      def deliver_outbound(run, content, tool_calls_count)
        result = CommandBus.dispatch(
          Messaging::Commands::SendOutboundMessage,
          conversation: @conversation,
          content: content,
          sender_name: I18n.t("ai.sender_name"),
          metadata: {
            "authored_by" => "ai",
            "source" => "ai",
            "ai_generated" => true,
            "agent_run_id" => run.id,
            "tool_calls_count" => tool_calls_count
          }
        )
        raise Ai::Errors::AgentError, result.error.to_s.presence || "outbound delivery failed" unless result.success

        result.message
      end

      def finalize_success(run, outcome, started_at)
        latency_milliseconds = elapsed_ms(started_at)
        status = outcome[:handoff] ? "handoff" : "completed"
        event_type = outcome[:handoff] ? OmniModa::KafkaTopics::AGENT_HANDOFF_TRIGGERED_EVENT :
                                         OmniModa::KafkaTopics::AGENT_RUN_COMPLETED_EVENT
        write_transaction do
          run.update!(
            status: status,
            model_name: outcome[:model_name],
            prompt_tokens: outcome[:prompt_tokens],
            completion_tokens: outcome[:completion_tokens],
            tool_calls_count: outcome[:tool_calls_count],
            latency_milliseconds: latency_milliseconds,
            response_text: outcome[:response_text],
            error_message: nil,
            metadata: run.metadata.merge("handoff" => outcome[:handoff])
          )
          record_agent_event(
            event_type: event_type,
            run: run,
            payload: {
              agent_run_id: run.id,
              conversation_id: @conversation.id,
              branch_id: run.branch_id,
              status: status,
              model_name: run.model_name,
              prompt_tokens: run.prompt_tokens,
              completion_tokens: run.completion_tokens,
              tool_calls_count: run.tool_calls_count,
              latency_milliseconds: run.latency_milliseconds,
              message_id: outcome[:outbound_message]&.id
            }
          )
        end

        Result.new(
          success: true,
          handled: true,
          agent_run: run,
          conversation: @conversation,
          message: outcome[:outbound_message],
          response_text: outcome[:response_text],
          handoff: outcome[:handoff],
          error: nil
        )
      end

      def finalize_failure(run, error, started_at)
        message = sanitize_error(error)
        latency_milliseconds = elapsed_ms(started_at)
        metrics = @run_metrics || { prompt_tokens: 0, completion_tokens: 0, tool_calls_count: 0, model_name: nil }
        write_transaction do
          run.update!(
            status: "failed",
            model_name: metrics[:model_name],
            prompt_tokens: metrics[:prompt_tokens].to_i,
            completion_tokens: metrics[:completion_tokens].to_i,
            tool_calls_count: metrics[:tool_calls_count].to_i,
            latency_milliseconds: latency_milliseconds,
            error_message: message,
            metadata: run.metadata.merge("failed" => true)
          )
          record_agent_event(
            event_type: OmniModa::KafkaTopics::AGENT_RUN_FAILED_EVENT,
            run: run,
            payload: {
              agent_run_id: run.id,
              conversation_id: @conversation.id,
              branch_id: run.branch_id,
              status: "failed",
              error: message,
              latency_milliseconds: latency_milliseconds
            }
          )
        end
      rescue StandardError
        nil
      end

      def record_agent_event(event_type:, run:, payload:)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: event_type,
          aggregate_type: "AgentRun",
          aggregate_id: run.id,
          payload: payload,
          branch_id: run.branch_id
        )
      end

      def build_messages
        history = @conversation.messages
          .where.not(id: @message.id)
          .order(created_at: :desc, id: :desc)
          .limit(MAX_HISTORY_MESSAGES)
          .to_a.reverse
        messages = history.map do |message|
          {
            role: message.inbound? ? "user" : "assistant",
            content: message.content.presence || "[media]"
          }
        end
        messages << { role: "user", content: @message.content.presence || "[media]" }
        messages
      end

      def system_prompt
        base = <<~PROMPT
          You are the OmniModa fashion store sales assistant for #{@conversation.tenant.name} (branch: #{@conversation.branch.name}).
          Use the deterministic tools to look up products, prices, stock and storefront links before answering.
          HARD INVARIANT: never invent stock counts, prices, SKU availability or storefront links. Every commercial fact in the final reply must come from a tool output.
          Use reserve_stock to hold inventory for a customer and create_pix_checkout to start a Pix order; never mutate stock directly.
          Use request_virtual_try_on for virtual try-on only; it enforces LGPD consent and asks for explicit opt-in when consent is missing.
          Reply to the customer in Brazilian Portuguese, concise and helpful. If the customer asks for a human or the request is outside catalog assistance, call request_human_handoff.
        PROMPT
        override = @conversation.tenant.ai_system_prompt_override.to_s.strip
        override.present? ? "#{override}\n\n#{base}" : base
      end

      def json_safe(value)
        case value
        when Hash
          value.to_h.deep_stringify_keys.transform_values { |item| json_safe(item) }
        when Array
          value.map { |item| json_safe(item) }
        else
          value
        end
      end

      def sanitize_error(error)
        text = error.message.to_s.truncate(500)
        key = ENV["GEMINI_API_KEY"].presence
        key ? text.gsub(key, "[REDACTED]") : text
      end

      def monotonic
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end

      def elapsed_ms(started_at)
        ((monotonic - started_at) * 1000).round.clamp(0, nil)
      end

      def env_integer(name, default)
        ENV.fetch(name, default).to_i
      end

      def env_float(name, default)
        ENV.fetch(name, default).to_f
      end
    end
  end
end
