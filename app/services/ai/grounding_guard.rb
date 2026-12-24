# frozen_string_literal: true

module Ai
  # Keeps stock, price and SKU claims grounded in deterministic tool outputs.
  # If the LLM invents a commercial fact, the reply falls back to a template
  # composed from the recorded tool results instead of sending it to the customer.
  class GroundingGuard
    CURRENCY_PATTERN = /R\$\s*\d[\d.,]*/i
    DECIMAL_PATTERN = /\b\d+[,.]\d{2}\b/
    STOCK_PATTERN = /(?:estoque\s*(?:de|com)?\s*(\d+))|(\d+)\s*(?:unidades?|pe[cç]as?|itens|dispon[ií]veis?|em\s+estoque)/i
    SKU_PATTERN = /SKU[\s:#-]*([A-Z0-9][A-Z0-9._-]*)/i

    class << self
      def ensure_grounded(content, tool_messages)
        return content if grounded?(content, tool_messages)

        fallback(tool_messages)
      end

      def grounded?(content, tool_messages)
        text = content.to_s.strip
        return true if text.blank?

        allowed = allowed_tokens(tool_messages)
        return false if ungrounded_currency?(text, allowed)
        return false if ungrounded_decimals?(text, allowed)
        return false if ungrounded_stock?(text, allowed)
        return false if ungrounded_sku?(text, allowed)

        true
      end

      def fallback(tool_messages)
        messages = Array(tool_messages).select { |message| message[:role].to_s == "tool" || message["role"].to_s == "tool" }
        return I18n.t("ai.responses.fallback") if messages.empty?

        normalized = messages.map do |message|
          {
            role: "tool",
            name: (message[:name] || message["name"]).to_s,
            content: (message[:content] || message["content"]).to_s
          }
        end
        Ai::ChatClient.new(provider: :stub).call(messages: normalized, tools: []).content.presence ||
          I18n.t("ai.responses.fallback")
      end

      private

      def allowed_tokens(tool_messages)
        values = []
        Array(tool_messages).each do |message|
          parsed = parse_content(message[:content] || message["content"])
          collect_values(parsed, values)
        end
        normalized = values.map { |value| value.to_s.downcase.gsub(/\s+/, "") }
        numbers = values.flat_map { |value| value.to_s.scan(/\d+(?:[.,]\d+)?/) }.map { |value| value.delete(".").tr(",", ".") }
        { strings: normalized, numbers: numbers.uniq }
      end

      def collect_values(value, output)
        case value
        when Hash
          value.each_value { |item| collect_values(item, output) }
        when Array
          value.each { |item| collect_values(item, output) }
        else
          output << value.to_s unless value.nil?
        end
      end

      def parse_content(content)
        return content if content.is_a?(Hash) || content.is_a?(Array)

        JSON.parse(content.to_s)
      rescue JSON::ParserError
        content.to_s
      end

      def ungrounded_currency?(text, allowed)
        text.scan(CURRENCY_PATTERN).any? do |match|
          normalized = match.downcase.gsub(/\s+/, "")
          allowed[:strings].none? { |value| value == normalized || value.include?(normalized) }
        end
      end

      def ungrounded_decimals?(text, allowed)
        text.scan(DECIMAL_PATTERN).any? do |match|
          decimal = match.tr(",", ".")
          allowed[:numbers].none? { |value| value == decimal || value.end_with?(decimal) }
        end
      end

      def ungrounded_stock?(text, allowed)
        matches = text.to_enum(:scan, STOCK_PATTERN).map { Regexp.last_match }
        matches.any? do |match|
          value = (match[1] || match[2]).to_s
          allowed[:numbers].none? { |number| number == value }
        end
      end

      def ungrounded_sku?(text, allowed)
        text.scan(SKU_PATTERN).flatten.any? do |sku|
          allowed[:strings].none? { |value| value.include?(sku.downcase) }
        end
      end
    end
  end
end
