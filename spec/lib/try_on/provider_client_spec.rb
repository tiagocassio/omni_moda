# frozen_string_literal: true

require "rails_helper"

RSpec.describe TryOn::ProviderClient do
  let(:tenant) { create(:tenant, slug: "try-on-provider-store") }

  around do |example|
    original = ENV["TRY_ON_STUB"]
    example.run
  ensure
    ENV["TRY_ON_STUB"] = original
  end

  it "returns a deterministic stub image outside explicit remote mode" do
    ENV["TRY_ON_STUB"] = nil
    client = described_class.for(tenant: tenant, provider: "stub")

    first = client.generate
    second = client.generate

    expect(client).to be_stub
    expect(first.success).to be(true)
    expect(first.provider).to eq("stub")
    expect(first.content_type).to eq("image/png")
    expect(first.image_data).to eq(second.image_data)
    expect(first.image_data).to start_with("\x89PNG".b)
    expect(first.external_job_id).to start_with("stub-")
    expect(client.inspect).to include("[REDACTED]")
  end

  it "redacts API keys from inspect and errors" do
    client = described_class.new(tenant: tenant, provider: "gemini_image", api_key: "super-secret-key")

    expect(client.inspect).not_to include("super-secret-key")
    expect(client.inspect).to include("[REDACTED]")
    expect(client.redact("failed with key=super-secret-key")).not_to include("super-secret-key")
  end

  it "rejects unsupported providers" do
    expect do
      described_class.new(tenant: tenant, provider: "unknown_provider")
    end.to raise_error(TryOn::ProviderClient::ConfigurationError)
  end

  it "fails cleanly when remote mode is forced without credentials" do
    ENV["TRY_ON_STUB"] = "false"
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("GEMINI_API_KEY").and_return(nil)
    allow(ENV).to receive(:[]).with("TRY_ON_API_KEY").and_return(nil)

    result = described_class.new(tenant: tenant, provider: "gemini_image", api_key: nil).generate

    expect(result.success).to be(false)
    expect(result.error).to include("credentials")
  end

  it "defaults production to the remote provider and refuses to stub implicitly" do
    allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("TRY_ON_PROVIDER").and_return(nil)
    allow(ENV).to receive(:[]).with("TRY_ON_STUB").and_return(nil)

    client = described_class.new(tenant: tenant)

    expect(client.provider).to eq("gemini_image")
    expect(client.stub?).to be(false)
  end
end
