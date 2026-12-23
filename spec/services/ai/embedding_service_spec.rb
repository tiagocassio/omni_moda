require "rails_helper"

RSpec.describe Ai::EmbeddingService do
  around do |example|
    keys = %w[GEMINI_API_KEY EMBEDDING_PROVIDER EMBEDDING_DIMENSIONS GEMINI_EMBEDDING_MODEL GEMINI_API_BASE_URL]
    saved = keys.index_with { |key| ENV[key] }
    example.run
  ensure
    keys.each { |key| saved[key].nil? ? ENV.delete(key) : ENV[key] = saved[key] }
  end

  before do
    %w[GEMINI_API_KEY EMBEDDING_PROVIDER EMBEDDING_DIMENSIONS GEMINI_EMBEDDING_MODEL GEMINI_API_BASE_URL].each do |key|
      ENV.delete(key)
    end
  end

  describe "provider selection" do
    it "uses the stub when no Gemini key is configured" do
      expect(described_class.provider).to eq(:stub)
    end

    it "uses Gemini when a key is configured" do
      ENV["GEMINI_API_KEY"] = "test-key"

      expect(described_class.provider).to eq(:gemini)
    end

    it "allows forcing the provider through EMBEDDING_PROVIDER" do
      ENV["GEMINI_API_KEY"] = "test-key"
      ENV["EMBEDDING_PROVIDER"] = "stub"

      expect(described_class.provider).to eq(:stub)
    end
  end

  describe "stub adapter" do
    before do
      ENV["EMBEDDING_PROVIDER"] = "stub"
      ENV["EMBEDDING_DIMENSIONS"] = "8"
    end

    it "reads dimensions from EMBEDDING_DIMENSIONS and defaults to 768" do
      expect(described_class.dimensions).to eq(8)

      ENV.delete("EMBEDDING_DIMENSIONS")
      expect(described_class.dimensions).to eq(768)
    end

    it "returns the configured number of dimensions" do
      expect(described_class.call("Vestido floral").size).to eq(8)
    end

    it "is deterministic for the same text and differs for other text" do
      first = described_class.call("Vestido floral")
      second = described_class.call("Vestido floral")
      other = described_class.call("Calça jeans")

      expect(first).to eq(second)
      expect(first).not_to eq(other)
    end

    it "normalizes the vector to unit length" do
      vector = described_class.call("Vestido floral")
      norm = Math.sqrt(vector.sum { |value| value * value })

      expect(norm).to be_within(1e-6).of(1.0)
    end

    it "rejects blank text" do
      expect { described_class.call("  ") }.to raise_error(ArgumentError)
    end
  end

  describe "Gemini adapter" do
    before do
      ENV["GEMINI_API_KEY"] = "test-key"
      ENV["EMBEDDING_PROVIDER"] = "gemini"
      ENV["EMBEDDING_DIMENSIONS"] = "4"
    end

    it "posts to the Gemini embedContent endpoint and returns the values" do
      request_body = JSON.generate(
        model: "models/text-embedding-004",
        content: { parts: [ { text: "Vestido floral" } ] },
        outputDimensionality: 4
      )
      stub_request(:post, "https://generativelanguage.googleapis.com/v1beta/models/text-embedding-004:embedContent")
        .with(body: request_body, headers: { "x-goog-api-key" => "test-key" })
        .to_return(
          status: 200,
          body: { embedding: { values: [ 0.1, 0.2, 0.3, 0.4 ] } }.to_json,
          headers: { "Content-Type" => "application/json" }
        )

      expect(described_class.call("Vestido floral")).to eq([ 0.1, 0.2, 0.3, 0.4 ])
    end

    it "uses the configured model and base URL" do
      ENV["GEMINI_EMBEDDING_MODEL"] = "gemini-embedding-001"
      ENV["GEMINI_API_BASE_URL"] = "https://embeddings.example.test"
      stub_request(:post, "https://embeddings.example.test/v1beta/models/gemini-embedding-001:embedContent")
        .to_return(status: 200, body: { embedding: { values: [ 1.0 ] } }.to_json, headers: { "Content-Type" => "application/json" })

      expect(described_class.call("Vestido")).to eq([ 1.0 ])
    end

    it "raises an error when Gemini responds with a failure" do
      stub_request(:post, %r{generativelanguage\.googleapis\.com}).to_return(status: 500, body: "boom")

      expect { described_class.call("Vestido") }.to raise_error(Ai::EmbeddingService::Error, /500/)
    end

    it "raises an error when the response has no embedding values" do
      stub_request(:post, %r{generativelanguage\.googleapis\.com})
        .to_return(status: 200, body: {}.to_json, headers: { "Content-Type" => "application/json" })

      expect { described_class.call("Vestido") }.to raise_error(Ai::EmbeddingService::Error, /embedding values/)
    end
  end
end
