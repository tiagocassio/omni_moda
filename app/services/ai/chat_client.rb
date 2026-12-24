# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

module Ai
  # Provider-agnostic chat adapter for the sales agent. Uses Gemini when
  # GEMINI_API_KEY is configured and a deterministic stub in dev/test when the
  # key is missing or AI_STUB=true. API keys never appear in errors or inspect.
  class ChatClient
    class Error < StandardError; end
    class MissingCredentialsError < Error; end
    class TimeoutError < Error; end

    Response = Struct.new(
      :content, :tool_calls, :prompt_tokens, :completion_tokens, :model, :finish_reason, :confidence,
      keyword_init: true
    ) do
      def tool_calls?
        Array(tool_calls).any?
      end
    end

    DEFAULT_MODEL = "gemini-2.0-flash"
    DEFAULT_BASE_URL = "https://generativelanguage.googleapis.com"
    DEFAULT_TIMEOUT = 20
    STUB_MODEL = "stub"

    class << self
      def call(**kwargs)
        new.call(**kwargs)
      end

      def provider
        case ENV["AI_STUB"].to_s.downcase.presence
        when "true" then :stub
        when "false" then :gemini
        else
          return :gemini if api_key.present?
          return :gemini if Rails.env.production?

          :stub
        end
      end

      def api_key
        ENV["GEMINI_API_KEY"].presence
      end

      def model
        ENV["GEMINI_CHAT_MODEL"].presence || ENV["GEMINI_MODEL"].presence || DEFAULT_MODEL
      end

      def base_url
        ENV.fetch("GEMINI_API_BASE_URL", DEFAULT_BASE_URL).delete_suffix("/")
      end

      def timeout
        ENV.fetch("AI_TIMEOUT_SECONDS", DEFAULT_TIMEOUT).to_f
      end
    end

    attr_reader :provider, :model, :base_url

    def initialize(provider: nil, model: nil, base_url: nil, api_key: nil)
      @provider = (provider || self.class.provider).to_sym
      @model = model.presence || self.class.model
      @base_url = (base_url.presence || self.class.base_url).to_s.delete_suffix("/")
      @api_key = api_key.presence || self.class.api_key
    end

    def call(system_prompt: "", messages: [], tools: [], max_output_tokens: 512, temperature: 0.2,
             timeout: nil)
      if provider == :stub
        stub_response(system_prompt: system_prompt, messages: messages, tools: tools)
      else
        gemini_response(
          system_prompt: system_prompt,
          messages: messages,
          tools: tools,
          max_output_tokens: max_output_tokens,
          temperature: temperature,
          timeout: timeout || self.class.timeout
        )
      end
    end

    def inspect
      "#<#{self.class.name} provider=#{provider} model=#{model} base_url=#{base_url}>"
    end

    private

    def gemini_response(system_prompt:, messages:, tools:, max_output_tokens:, temperature:, timeout:)
      raise MissingCredentialsError, "GEMINI_API_KEY is not configured" if @api_key.blank?

      uri = URI.parse("#{base_url}/v1beta/models/#{model}:generateContent")
      request = Net::HTTP::Post.new(uri)
      request["Content-Type"] = "application/json"
      request["x-goog-api-key"] = @api_key
      request.body = JSON.generate(request_body(system_prompt, messages, tools, max_output_tokens, temperature))

      response = Net::HTTP.start(
        uri.hostname, uri.port,
        use_ssl: uri.scheme == "https", open_timeout: [ timeout, 10 ].min, read_timeout: timeout
      ) { |http| http.request(request) }

      unless response.is_a?(Net::HTTPSuccess)
        raise Error, "Gemini chat failed (#{response.code}): #{redact(response.body.to_s[0, 200])}"
      end

      parse_gemini_response(response.body)
    rescue Net::OpenTimeout, Net::ReadTimeout
      raise TimeoutError, "Gemini chat timed out after #{timeout}s"
    rescue JSON::ParserError => e
      raise Error, "Gemini chat response was not valid JSON: #{redact(e.message)}"
    end

    def request_body(system_prompt, messages, tools, max_output_tokens, temperature)
      body = {
        contents: messages.map { |message| encode_message(message) },
        generationConfig: {
          maxOutputTokens: max_output_tokens,
          temperature: temperature
        }
      }
      body[:systemInstruction] = { parts: [ { text: system_prompt.to_s } ] } if system_prompt.to_s.present?
      body[:tools] = [ { functionDeclarations: tools.map { |tool| encode_tool(tool) } } ] if tools.present?
      body
    end

    def encode_message(message)
      role = (message[:role] || message["role"]).to_s
      content = message[:content] || message["content"]
      tool_calls = message[:tool_calls] || message["tool_calls"]

      case role
      when "assistant", "model"
        parts = []
        parts << { text: content.to_s } if content.present?
        Array(tool_calls).each do |call|
          parts << {
            functionCall: {
              name: (call[:name] || call["name"]).to_s,
              args: (call[:arguments] || call["arguments"] || {}).to_h
            }
          }
        end
        { role: "model", parts: parts }
      when "tool"
        name = (message[:name] || message["name"]).to_s
        response = parse_content(content)
        response = { result: response } unless response.is_a?(Hash)
        { role: "user", parts: [ { functionResponse: { name: name, response: response } } ] }
      else
        { role: "user", parts: [ { text: content.to_s } ] }
      end
    end

    def encode_tool(tool)
      {
        name: (tool[:name] || tool["name"]).to_s,
        description: (tool[:description] || tool["description"]).to_s,
        parameters: (tool[:parameters] || tool["parameters"] || { type: "OBJECT", properties: {} })
      }
    end

    def parse_gemini_response(body)
      parsed = JSON.parse(body)
      candidate = Array(parsed["candidates"]).first || {}
      parts = Array(candidate.dig("content", "parts"))
      text = parts.filter_map { |part| part["text"] }.join.strip
      calls = parts.filter_map { |part| part["functionCall"] }.map do |call|
        {
          "id" => SecureRandom.uuid,
          "name" => call["name"].to_s,
          "arguments" => (call["args"] || {}).to_h
        }
      end
      usage = parsed["usageMetadata"] || {}

      Response.new(
        content: text.presence,
        tool_calls: calls,
        prompt_tokens: usage["promptTokenCount"].to_i,
        completion_tokens: usage["candidatesTokenCount"].to_i,
        model: model,
        finish_reason: candidate["finishReason"] || parsed["finishReason"],
        confidence: parsed["confidence"].presence&.to_f
      )
    end

    def stub_response(system_prompt:, messages:, tools:)
      tool_names = Array(tools).map { |tool| (tool[:name] || tool["name"]).to_s }
      tool_messages = Array(messages).select { |message| (message[:role] || message["role"]).to_s == "tool" }
      last_user = Array(messages).reverse.find { |message| (message[:role] || message["role"]).to_s == "user" }
      user_text = (last_user ? (last_user[:content] || last_user["content"]) : "").to_s.strip

      if tool_messages.any?
        content = build_grounded_stub_content(tool_messages.last)
        return stub_result(content: content, prompt_tokens: estimate_tokens(system_prompt, messages), confidence: 0.9)
      end

      if (call = stub_tool_call(user_text, tool_names))
        return stub_result(content: nil, tool_calls: [ call ], prompt_tokens: estimate_tokens(system_prompt, messages),
                           confidence: 0.9)
      end

      content =
        if greeting?(user_text)
          I18n.t("ai.responses.greeting", store: Current.tenant&.name.to_s)
        else
          I18n.t("ai.responses.fallback")
        end
      stub_result(content: content, prompt_tokens: estimate_tokens(system_prompt, messages), confidence: 0.8)
    end

    def stub_result(content:, tool_calls: [], prompt_tokens: 0, confidence: 1.0)
      Response.new(
        content: content,
        tool_calls: tool_calls,
        prompt_tokens: prompt_tokens.to_i,
        completion_tokens: estimate_text_tokens(content),
        model: STUB_MODEL,
        finish_reason: tool_calls.any? ? "TOOL_CALLS" : "STOP",
        confidence: confidence
      )
    end

    def stub_tool_call(user_text, tool_names)
      if handoff_requested?(user_text) && tool_names.include?("request_human_handoff")
        return { "id" => SecureRandom.uuid, "name" => "request_human_handoff", "arguments" => { "reason" => user_text } }
      end

      sku = Ai::CatalogRetriever.extract_sku(user_text)
      sku ||= user_text.upcase if user_text.match?(/\A[A-Z0-9][A-Z0-9._-]{1,}\z/i)
      if sku.present? && try_on_requested?(user_text) && tool_names.include?("request_virtual_try_on")
        return { "id" => SecureRandom.uuid, "name" => "request_virtual_try_on", "arguments" => { "sku" => sku } }
      end
      if sku.present? && checkout_requested?(user_text) && tool_names.include?("create_pix_checkout")
        return { "id" => SecureRandom.uuid, "name" => "create_pix_checkout",
                 "arguments" => { "sku" => sku, "quantity" => requested_quantity(user_text) } }
      end
      if sku.present? && reservation_requested?(user_text) && tool_names.include?("reserve_stock")
        return { "id" => SecureRandom.uuid, "name" => "reserve_stock",
                 "arguments" => { "sku" => sku, "quantity" => requested_quantity(user_text) } }
      end
      if sku.present? && tool_names.include?("lookup_product_by_sku")
        return { "id" => SecureRandom.uuid, "name" => "lookup_product_by_sku", "arguments" => { "sku" => sku } }
      end

      if user_text.present? && !greeting?(user_text) && tool_names.include?("search_catalog")
        return {
          "id" => SecureRandom.uuid,
          "name" => "search_catalog",
          "arguments" => { "query" => user_text, "limit" => 5 }
        }
      end

      nil
    end

    def build_grounded_stub_content(tool_message)
      result = parse_content(tool_message[:content] || tool_message["content"])
      result = result.with_indifferent_access if result.is_a?(Hash)
      name = (tool_message[:name] || tool_message["name"]).to_s

      case name
      when "lookup_product_by_sku"
        lookup_reply(result)
      when "search_catalog"
        search_reply(result)
      when "check_branch_stock"
        stock_reply(result)
      when "get_storefront_links"
        links_reply(result)
      when "request_human_handoff"
        I18n.t("ai.responses.handoff")
      when "reserve_stock"
        reservation_reply(result)
      when "check_reservation_status"
        reservation_status_reply(result)
      when "create_pix_checkout"
        pix_checkout_reply(result)
      when "request_virtual_try_on"
        try_on_reply(result)
      else
        I18n.t("ai.responses.fallback")
      end
    end

    def lookup_reply(result)
      return I18n.t("ai.responses.product_not_found", sku: result[:sku].to_s) unless result[:found]

      product_reply(
        product: result[:product_name],
        sku: result[:sku],
        price: result[:price_brl] || result[:price],
        stock: result[:available_stock].to_i,
        storefront: storefront_url(result[:storefront_path])
      )
    end

    def search_reply(result)
      product = Array(result[:products]).first
      return I18n.t("ai.responses.catalog_empty", query: result[:query].to_s) if product.blank?

      product = product.with_indifferent_access
      variants = Array(product[:variants]).map { |variant| variant.with_indifferent_access if variant.respond_to?(:with_indifferent_access) }
      variant = variants.find { |item| item[:in_stock] } || variants.first || {}
      product_reply(
        product: product[:name],
        sku: variant[:sku],
        price: variant[:price_brl] || product[:price_range_brl],
        stock: product[:available_stock].to_i,
        storefront: nil
      )
    end

    def stock_reply(result)
      variant = Array(result[:variants]).first
      return I18n.t("ai.responses.stock_empty") unless variant

      variant = variant.with_indifferent_access
      I18n.t(
        "ai.responses.stock_summary",
        product: result[:product_id].to_s,
        sku: variant[:sku].to_s,
        size: variant[:size].to_s,
        color: variant[:color].to_s,
        stock: variant[:available_stock].to_i,
        price: variant[:price_cents] ? ProductVariant.format_brl(variant[:price_cents]) : ""
      )
    end

    def links_reply(result)
      return I18n.t("ai.responses.product_not_found", sku: result[:product_id].to_s) unless result[:found]

      I18n.t(
        "ai.responses.links",
        product: result[:product_name].to_s,
        storefront: result[:storefront_url].to_s,
        whatsapp: result[:whatsapp_url].to_s,
        instagram: result[:instagram_direct_url].to_s
      )
    end

    def product_reply(product:, sku:, price:, stock:, storefront:)
      if stock.to_i <= 0
        I18n.t("ai.responses.product_unavailable", product: product.to_s, sku: sku.to_s, price: price.to_s,
                                                   storefront: storefront.to_s)
      else
        I18n.t("ai.responses.product_found", product: product.to_s, sku: sku.to_s, price: price.to_s,
                                             stock: stock.to_i, storefront: storefront.to_s)
      end
    end

    def storefront_url(path)
      return nil if path.blank?

      "#{Social::Urls.base_url}#{path}"
    end

    def reservation_reply(result)
      unless result[:success]
        return I18n.t("ai.responses.reservation_failed", sku: result[:sku].to_s, error: result[:error].to_s)
      end

      I18n.t(
        "ai.responses.reservation_created",
        quantity: result[:quantity].to_i,
        sku: result[:sku].to_s,
        expires_at: result[:expires_at].to_s,
        reservation_id: result[:reservation_id].to_s
      )
    end

    def reservation_status_reply(result)
      return I18n.t("ai.responses.reservation_not_found") unless result[:found]

      I18n.t(
        "ai.responses.reservation_status",
        reservation_id: result[:reservation_id].to_s,
        status: result[:status].to_s,
        remaining_seconds: result[:remaining_seconds].to_i
      )
    end

    def pix_checkout_reply(result)
      unless result[:success]
        return I18n.t("ai.responses.pix_checkout_failed", error: result[:error].to_s)
      end

      I18n.t(
        "ai.responses.pix_checkout_created",
        order_code: result[:order_code].to_s,
        total_brl: result[:total_brl].to_s,
        qr_code_payload: result[:qr_code_payload].to_s,
        expires_at: result[:expires_at].to_s
      )
    end

    def try_on_reply(result)
      if result[:consent_required] || result[:requires_consent]
        return I18n.t("ai.responses.try_on_consent_required", product: result[:product_name].to_s)
      end
      unless result[:success]
        return I18n.t("ai.responses.try_on_failed", error: result[:error].to_s)
      end

      I18n.t(
        "ai.responses.try_on_requested",
        product: result[:product_name].to_s,
        job_id: result[:try_on_job_id].to_s,
        expires_at: result[:expires_at].to_s
      )
    end

    def try_on_requested?(text)
      text.match?(/\b(provador|provar|prova virtual|experimentar virtual|virtual try.?on)\b/i)
    end

    def reservation_requested?(text)
      text.match?(/\b(reservar|reserva|reserve)\b/i)
    end

    def checkout_requested?(text)
      text.match?(/\b(pix|checkout|pagar|pagamento|finalizar compra)\b/i)
    end

    def requested_quantity(text)
      text[/\b(\d+)\s*(?:unidades?|pe[cç]as?|itens?)\b/i, 1].to_i.clamp(1, 20)
    end

    def handoff_requested?(text)
      text.match?(/\b(atendente|humano|humana|human|handoff|pessoa de verdade)\b/i)
    end

    def greeting?(text)
      text.match?(/\A(oi|olá|ola|hi|hello|bom dia|boa tarde|boa noite)[!.,\s]*\z/i)
    end

    def estimate_tokens(*values)
      estimate_text_tokens(values.flatten.map { |value| value.is_a?(String) ? value : value.to_s }.join(" "))
    end

    def estimate_text_tokens(text)
      text.to_s.split(/\s+/).reject(&:blank?).size
    end

    def parse_content(content)
      return content if content.is_a?(Hash)

      parsed = JSON.parse(content.to_s)
      parsed
    rescue JSON::ParserError
      content.to_s
    end

    def redact(text)
      return text if @api_key.blank?

      text.to_s.gsub(@api_key, "[REDACTED]")
    end
  end
end
