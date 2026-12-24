# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ai::ChatClient do
  around do |example|
    keys = %w[GEMINI_API_KEY AI_STUB GEMINI_CHAT_MODEL GEMINI_API_BASE_URL AI_TIMEOUT_SECONDS]
    saved = keys.index_with { |key| ENV[key] }
    example.run
  ensure
    keys.each { |key| saved[key].nil? ? ENV.delete(key) : ENV[key] = saved[key] }
  end

  before do
    %w[GEMINI_API_KEY AI_STUB GEMINI_CHAT_MODEL GEMINI_API_BASE_URL AI_TIMEOUT_SECONDS].each { |key| ENV.delete(key) }
  end

  describe "provider selection" do
    it "uses the stub when no key is configured and AI_STUB is blank" do
      expect(described_class.provider).to eq(:stub)
    end

    it "uses Gemini when GEMINI_API_KEY is configured" do
      ENV["GEMINI_API_KEY"] = "chat-secret"

      expect(described_class.provider).to eq(:gemini)
    end

    it "honors AI_STUB=true and AI_STUB=false" do
      ENV["GEMINI_API_KEY"] = "chat-secret"
      ENV["AI_STUB"] = "true"
      expect(described_class.provider).to eq(:stub)

      ENV["AI_STUB"] = "false"
      ENV.delete("GEMINI_API_KEY")
      expect(described_class.provider).to eq(:gemini)
    end
  end

  describe "stub responses" do
    let(:tools) { Ai::Tools::Registry.definitions }

    it "returns a greeting for a simple greeting without tool calls" do
      response = described_class.call(system_prompt: "sys", messages: [ { role: "user", content: "Olá!" } ], tools: tools)

      expect(response.content).to eq(I18n.t("ai.responses.greeting"))
      expect(response.tool_calls).to be_empty
      expect(response.model).to eq("stub")
      expect(response.prompt_tokens).to be > 0
      expect(response.confidence).to be > 0.5
    end

    it "requests an exact SKU lookup and replies with grounded tool values" do
      response = described_class.call(
        system_prompt: "sys",
        messages: [ { role: "user", content: "Quero o SKU: VEST-001" } ],
        tools: tools
      )

      expect(response.tool_calls.first["name"]).to eq("lookup_product_by_sku")
      expect(response.tool_calls.first["arguments"]["sku"]).to eq("VEST-001")

      tool_result = {
        "found" => true, "product_name" => "Vestido Midi", "sku" => "VEST-001",
        "price_brl" => "R$ 129,90", "available_stock" => 3, "storefront_path" => "/s/demo"
      }
      final = described_class.call(
        system_prompt: "sys",
        messages: [
          { role: "user", content: "Quero o SKU: VEST-001" },
          { role: "tool", name: "lookup_product_by_sku", content: tool_result.to_json }
        ],
        tools: tools
      )

      expect(final.content).to include("Vestido Midi", "R$ 129,90", "3 unidade")
      expect(final.content).to include("/s/demo")
    end

    it "requests a human handoff when the customer asks for an attendant" do
      response = described_class.call(
        system_prompt: "sys",
        messages: [ { role: "user", content: "Quero falar com um atendente humano" } ],
        tools: tools
      )

      expect(response.tool_calls.first["name"]).to eq("request_human_handoff")
    end

    it "requests a catalog search for product questions" do
      response = described_class.call(
        system_prompt: "sys",
        messages: [ { role: "user", content: "Tem vestido floral?" } ],
        tools: tools
      )

      expect(response.tool_calls.first["name"]).to eq("search_catalog")
      expect(response.tool_calls.first["arguments"]["query"]).to eq("Tem vestido floral?")
    end
  end

  describe "Gemini adapter" do
    before do
      ENV["GEMINI_API_KEY"] = "chat-secret-key"
      ENV["AI_STUB"] = "false"
      ENV["GEMINI_CHAT_MODEL"] = "gemini-test"
      ENV["GEMINI_API_BASE_URL"] = "https://chat.example.test"
    end

    it "posts to generateContent, sends the key in a header and parses text, tool calls and tokens" do
      request_body = JSON.generate(
        contents: [ { role: "user", parts: [ { text: "Oi" } ] } ],
        generationConfig: { maxOutputTokens: 256, temperature: 0.1 },
        systemInstruction: { parts: [ { text: "sys prompt" } ] },
        tools: [ { functionDeclarations: [ {
          name: "lookup_product_by_sku", description: "desc",
          parameters: { type: "OBJECT", properties: { sku: { type: "STRING" } }, required: [ "sku" ] }
        } ] } ]
      )
      stub_request(:post, "https://chat.example.test/v1beta/models/gemini-test:generateContent")
        .with(headers: { "x-goog-api-key" => "chat-secret-key" }, body: request_body)
        .to_return(
          status: 200,
          body: {
            candidates: [ {
              content: { parts: [ { text: "Vou verificar" }, { functionCall: { name: "lookup_product_by_sku",
                                                                              args: { sku: "VEST-001" } } } ] },
              finishReason: "STOP"
            } ],
            usageMetadata: { promptTokenCount: 11, candidatesTokenCount: 7 }
          }.to_json,
          headers: { "Content-Type" => "application/json" }
        )

      response = described_class.call(
        system_prompt: "sys prompt",
        messages: [ { role: "user", content: "Oi" } ],
        tools: tools_for_request,
        max_output_tokens: 256,
        temperature: 0.1
      )

      expect(response.content).to eq("Vou verificar")
      expect(response.tool_calls.first["name"]).to eq("lookup_product_by_sku")
      expect(response.tool_calls.first["arguments"]).to eq("sku" => "VEST-001")
      expect(response.prompt_tokens).to eq(11)
      expect(response.completion_tokens).to eq(7)
      expect(response.model).to eq("gemini-test")
    end

    it "redacts the API key from errors and inspect" do
      stub_request(:post, %r{chat\.example\.test}).to_return(status: 500, body: "key chat-secret-key failed")

      expect do
        described_class.call(system_prompt: "sys", messages: [ { role: "user", content: "Oi" } ], tools: [])
      end.to raise_error(Ai::ChatClient::Error) { |error| expect(error.message).not_to include("chat-secret-key") }
      expect(described_class.new.inspect).not_to include("chat-secret-key")
    end

    it "raises missing credentials when Gemini is forced without a key" do
      ENV.delete("GEMINI_API_KEY")

      expect do
        described_class.new(provider: :gemini).call(messages: [ { role: "user", content: "Oi" } ])
      end.to raise_error(Ai::ChatClient::MissingCredentialsError)
    end
  end

  def tools_for_request
    [ {
      name: "lookup_product_by_sku", description: "desc",
      parameters: { type: "OBJECT", properties: { sku: { type: "STRING" } }, required: [ "sku" ] }
    } ]
  end
end
