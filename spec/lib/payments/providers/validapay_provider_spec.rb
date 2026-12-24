# frozen_string_literal: true

require "rails_helper"

RSpec.describe Payments::Providers::ValidapayProvider do
  let(:tenant) { create(:tenant, slug: "validapay-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:order) do
    create(:order, tenant: tenant, branch: branch, customer_name: "Ana Silva",
                   customer_contact: "5511999998888", total_cents: 12_990)
  end
  let!(:integration) do
    create(
      :payment_integration,
      provider: "validapay",
      active: true,
      settings: {
        "base_url" => "https://sandbox.validapay.com.br",
        "auth_url" => "https://oauth2-sandbox.validapay.com.br"
      },
      credentials: {
        "client_id" => "client-validapay",
        "client_secret" => "secret-validapay",
        "webhook_secret" => "webhook-validapay"
      }
    )
  end
  let(:token_url) { "https://oauth2-sandbox.validapay.com.br/auth/token" }
  let(:charges_url) { "https://sandbox.validapay.com.br/v1/charges/pix" }
  let(:json_headers) { { "Content-Type" => "application/json" } }
  let(:provider) { described_class.new(integration: integration, tenant: tenant, branch: branch) }

  around do |example|
    keys = %w[
      VALIDAPAY_CLIENT_ID VALIDAPAY_CLIENT_SECRET VALIDAPAY_WEBHOOK_SECRET
      VALIDAPAY_BASE_URL VALIDAPAY_AUTH_URL PIX_PROVIDER PIX_STUB
    ]
    saved = keys.index_with { |key| ENV[key] }
    example.run
  ensure
    keys.each { |key| saved[key].nil? ? ENV.delete(key) : ENV[key] = saved[key] }
  end

  before do
    %w[
      VALIDAPAY_CLIENT_ID VALIDAPAY_CLIENT_SECRET VALIDAPAY_WEBHOOK_SECRET
      VALIDAPAY_BASE_URL VALIDAPAY_AUTH_URL PIX_PROVIDER PIX_STUB
    ].each { |key| ENV.delete(key) }
    Rails.cache.clear
  end

  def stub_token(token: "token-validapay", client_id: "client-validapay", client_secret: "secret-validapay", times: nil)
    stub = stub_request(:post, token_url)
      .with(
        headers: { "Content-Type" => "application/x-www-form-urlencoded" },
        body: hash_including(
          "grant_type" => "client_credentials",
          "client_id" => client_id,
          "client_secret" => client_secret,
          "scope" => "charges/write"
        )
      )
      .to_return(
        status: 200,
        body: { access_token: token, expires_in: 3600, token_type: "Bearer" }.to_json,
        headers: json_headers
      )
    stub = stub.times(times) if times
    stub
  end

  def charge_response(overrides = {})
    {
      chargeId: "cha_1771511282731_validapay",
      emv: "00020101021226580014BR.GOV.BCB.PIX0136charge",
      qrCode: "data:image/png;base64,abc123",
      metadata: { external_reference: "PIX-FROM-PROVIDER" }
    }.merge(overrides).to_json
  end

  it "caches the OAuth token per integration/client" do
    stub_token(times: 1)
    stub_request(:post, charges_url)
      .with(headers: { "Authorization" => "Bearer token-validapay" })
      .to_return(status: 200, body: charge_response, headers: json_headers)

    first = described_class.new(integration: integration, tenant: tenant, branch: branch)
    second = described_class.new(integration: integration, tenant: tenant, branch: branch)

    expect(first.create_pix_charge(order: order, expires_at: 30.minutes.from_now).success).to be(true)
    expect(second.create_pix_charge(order: order, expires_at: 30.minutes.from_now).success).to be(true)

    expect(WebMock).to have_requested(:post, token_url).once
    expect(WebMock).to have_requested(:post, charges_url).twice
  end

  it "creates a Pix charge with official ValidaPay payload mapping and response fields" do
    stub_token
    captured = nil
    expires_at = 30.minutes.from_now
    customer = {
      name: "Ana Silva", email: "ana@example.com", document: "12345678909",
      cep: "01310100", phone: "11999998888"
    }
    stub_request(:post, charges_url)
      .with(headers: { "Authorization" => "Bearer token-validapay", "Content-Type" => "application/json" })
      .with do |request|
        captured = JSON.parse(request.body)
        true
      end
      .to_return(status: 200, body: charge_response, headers: json_headers)

    result = provider.create_pix_charge(order: order, customer: customer, expires_at: expires_at)

    expect(result.success).to be(true)
    expect(result.provider).to eq("validapay")
    expect(result.external_reference).to eq("PIX-FROM-PROVIDER")
    expect(result.transaction_id).to eq("cha_1771511282731_validapay")
    expect(result.qr_code_payload).to eq("00020101021226580014BR.GOV.BCB.PIX0136charge")
    expect(result.qr_code_url).to eq("data:image/png;base64,abc123")
    expect(result.expires_at).to be_within(1.second).of(expires_at)
    expect(result.raw_payload).to include("chargeId" => "cha_1771511282731_validapay", "amount_cents" => 12_990)
    expect(captured["amount"]).to eq(129.9)
    expect(captured["paymentMethod"]).to eq("pix")
    expect(captured["externalTxid"]).to eq(order.code)
    expect(captured["expiration"]).to eq(expires_at.to_date.iso8601)
    expect(captured["customer"]).to include(
      "name" => "Ana Silva",
      "email" => "ana@example.com",
      "documentNumber" => "12345678909",
      "cep" => "01310100",
      "phone" => "+11999998888"
    )
    expect(captured["metadata"]).to include(
      "tenant_id" => tenant.id,
      "branch_id" => branch.id,
      "order_id" => order.id,
      "order_code" => order.code
    )
    expect(captured["metadata"]["external_reference"]).to match(/\APIX-[0-9A-F]{16}\z/)
  end

  it "omits COBV fields when customer data is incomplete" do
    stub_token
    captured = nil
    stub_request(:post, charges_url)
      .with do |request|
        captured = JSON.parse(request.body)
        true
      end
      .to_return(status: 200, body: charge_response, headers: json_headers)

    provider.create_pix_charge(
      order: order,
      customer: { name: "Ana Silva", email: "ana@example.com", document: "12345678909" },
      expires_at: 30.minutes.from_now
    )

    expect(captured).not_to have_key("expiration")
    expect(captured["customer"]).to eq("email" => "ana@example.com", "documentNumber" => "12345678909")
  end

  it "supports fallback response fields and retries after an expired token" do
    stub_request(:post, token_url)
      .to_return(
        { status: 200, body: { access_token: "old-token", expires_in: 3600 }.to_json, headers: json_headers },
        { status: 200, body: { access_token: "new-token", expires_in: 3600 }.to_json, headers: json_headers }
      )
    stub_request(:post, charges_url)
      .with(headers: { "Authorization" => "Bearer old-token" })
      .to_return(status: 401, body: { error: { message: "expired", code: "UNAUTHORIZED" } }.to_json, headers: json_headers)
    stub_request(:post, charges_url)
      .with(headers: { "Authorization" => "Bearer new-token" })
      .to_return(
        status: 200,
        body: {
          copy_and_paste: "copy-paste-code",
          qr_code_url: "https://cdn.example.test/qr.png",
          txid: "txid-123",
          external_reference: "external-ref-123",
          expiration: (Time.current + 1.hour).iso8601
        }.to_json,
        headers: json_headers
      )

    result = provider.create_pix_charge(order: order, expires_at: 30.minutes.from_now)

    expect(result.qr_code_payload).to eq("copy-paste-code")
    expect(result.qr_code_url).to eq("https://cdn.example.test/qr.png")
    expect(result.transaction_id).to eq("txid-123")
    expect(result.external_reference).to eq("external-ref-123")
    expect(WebMock).to have_requested(:post, token_url).twice
  end

  it "raises typed API errors and redacts secrets from errors and inspect" do
    stub_request(:post, token_url)
      .to_return(status: 401, body: { error: { message: "client_secret=secret-validapay token-validapay", code: "INVALID_CLIENT" } }.to_json)

    expect { provider.create_pix_charge(order: order, expires_at: 30.minutes.from_now) }
      .to raise_error(Payments::PixProvider::ApiError) do |error|
        expect(error.status).to eq(401)
        expect(error.code).to eq("INVALID_CLIENT")
        expect(error.message).not_to include("secret-validapay")
        expect(error.message).to include("[REDACTED]")
      end
    expect(provider.inspect).not_to include("client-validapay", "secret-validapay", "token-validapay")
    expect(provider.inspect).to include("configured=true", "integration_id=#{integration.id}")
  end

  it "wraps ambiguous read timeouts in a redacted ApiError with timeout code" do
    stub_request(:post, token_url).to_raise(Net::ReadTimeout.new("read timeout"))
    expect do
      provider.create_pix_charge(order: order, expires_at: 30.minutes.from_now)
    end.to raise_error(Payments::PixProvider::ApiError) do |error|
      expect(error.code).to eq("timeout")
      expect(error.ambiguous).to be(true)
      expect(error.message).not_to include("secret-validapay")
    end
  end

  it "is selected through the PixProvider factory when the global Pix route points to validapay" do
    create(:payment_route, payment_integration: integration, payment_method: "pix", priority: 1)
    stub_token
    captured = nil
    stub_request(:post, charges_url)
      .with do |request|
        captured = JSON.parse(request.body)
        true
      end
      .to_return(status: 200, body: charge_response(metadata: { external_reference: "PIX-FACTORY" }), headers: json_headers)

    result = nil
    within_tenant(tenant, branch: branch) do
      result = Payments::PixProvider.for(tenant: tenant, branch: branch).create_payment(
        order: order,
        expires_at: 30.minutes.from_now
      )
      attempt = PaymentAttempt.order(:started_at).last
      expect(attempt).to have_attributes(provider: "validapay", status: "succeeded", payment_integration_id: integration.id)
    end

    expect(result.provider).to eq("validapay")
    expect(result.success).to be(true)
    expect(result.external_reference).to eq("PIX-FACTORY")
    expect(result.qr_code_url).to eq("data:image/png;base64,abc123")
    expect(captured["amount"]).to eq(129.9)
    expect(captured["metadata"]).to include("tenant_id" => tenant.id, "order_id" => order.id)
  end

  it "never silently falls back to the stub in production when credentials are missing" do
    allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))
    integration.update!(credentials: {})
    create(:payment_route, payment_integration: integration, payment_method: "pix", priority: 1)

    expect do
      within_tenant(tenant, branch: branch) do
        Payments::PixProvider.for(tenant: tenant, branch: branch).create_payment(order: order)
      end
    end.to raise_error(Payments::PixProvider::ConfigurationError, /ValidaPay client credentials/)
  end

  it "verifies the composite ValidaPay webhook signature and rejects invalid or stale signatures" do
    raw_body = { event: "payment.success", chargeId: "cha_1" }.to_json
    timestamp = (Time.current.to_f * 1000).to_i
    signature = OpenSSL::HMAC.hexdigest("SHA256", "webhook-validapay", "#{timestamp}.#{raw_body}")
    headers = { "X-Webhook-Signature" => "t=#{timestamp},v1=#{signature}" }

    expect(provider.verify_webhook!(raw_body: raw_body, headers: headers)).to be(true)
    expect(described_class.verify_webhook!(raw_body: raw_body, headers: headers, secret: "webhook-validapay")).to be(true)

    invalid_headers = { "X-Webhook-Signature" => "t=#{timestamp},v1=deadbeef" }
    expect { provider.verify_webhook!(raw_body: raw_body, headers: invalid_headers) }
      .to raise_error(Payments::PixProvider::WebhookSignatureError)

    old_timestamp = ((Time.current - 10.minutes).to_f * 1000).to_i
    old_signature = OpenSSL::HMAC.hexdigest("SHA256", "webhook-validapay", "#{old_timestamp}.#{raw_body}")
    old_headers = { "X-Webhook-Signature" => "t=#{old_timestamp},v1=#{old_signature}" }
    expect { provider.verify_webhook!(raw_body: raw_body, headers: old_headers) }
      .to raise_error(Payments::PixProvider::WebhookSignatureError)

    simple = "sha256=#{OpenSSL::HMAC.hexdigest("SHA256", "webhook-validapay", raw_body)}"
    expect(described_class.verify_webhook!(raw_body: raw_body, headers: { "X-Webhook-Signature" => simple }, secret: "webhook-validapay")).to be(true)
  end
end
