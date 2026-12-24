# frozen_string_literal: true

require "rails_helper"

RSpec.describe Payments::ChargeProcessor do
  let(:tenant) { create(:tenant, slug: "charge-processor-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:order) { create(:order, tenant: tenant, branch: branch, total_cents: 12_990) }
  let!(:validapay) { create(:payment_integration, provider: "validapay", active: true) }
  let!(:asaas) { create(:payment_integration, provider: "asaas", active: true) }
  let!(:pagarme) { create(:payment_integration, provider: "pagarme", active: true) }

  before do
    Rails.cache.clear
    ENV.delete("PAYMENT_CIRCUIT_FAILURE_THRESHOLD")
    ENV.delete("PAYMENT_CIRCUIT_COOLDOWN_SECONDS")
  end

  after do
    ENV.delete("PAYMENT_CIRCUIT_FAILURE_THRESHOLD")
    ENV.delete("PAYMENT_CIRCUIT_COOLDOWN_SECONDS")
  end

  def success_result(provider:, reference: "REF-#{SecureRandom.hex(3)}")
    Payments::PixProvider::Result.new(
      success: true,
      provider: provider,
      external_reference: reference,
      transaction_id: "TX-#{SecureRandom.hex(3)}",
      qr_code_payload: "000201#{provider}",
      qr_code_url: nil,
      expires_at: 15.minutes.from_now,
      raw_payload: { "amount_cents" => 12_990, "provider" => provider },
      error: nil
    )
  end

  def failing_adapter(error)
    adapter = double("adapter")
    allow(adapter).to receive(:create_pix_charge).and_raise(error)
    adapter
  end

  def succeeding_adapter(result)
    adapter = double("adapter")
    allow(adapter).to receive(:create_pix_charge).and_return(result)
    adapter
  end

  def process(payment_method: "pix", provider_override: nil)
    within_tenant(tenant, branch: branch) do
      described_class.call(
        payment_method: payment_method,
        order: order,
        tenant: tenant,
        branch: branch,
        provider_override: provider_override
      )
    end
  end

  it "routes to the first provider and records a successful attempt" do
    create(:payment_route, payment_integration: validapay, payment_method: "pix", priority: 1)
    result = success_result(provider: "validapay")
    allow(Payments::Providers::ValidapayProvider).to receive(:new).and_return(succeeding_adapter(result))

    expect(process.provider).to eq("validapay")
    attempt = within_tenant(tenant, branch: branch) { PaymentAttempt.order(:started_at).last }
    expect(attempt).to have_attributes(
      provider: "validapay", status: "succeeded", payment_integration: validapay,
      external_reference: result.external_reference, transaction_id: result.transaction_id, error_code: nil
    )
    expect(attempt.duration_milliseconds).to be >= 0
  end

  it "fails over to Asaas when ValidaPay returns a 5xx availability error" do
    create(:payment_route, payment_integration: validapay, payment_method: "pix", priority: 1)
    create(:payment_route, payment_integration: asaas, payment_method: "pix", priority: 2)
    allow(Payments::Providers::ValidapayProvider).to receive(:new)
      .and_return(failing_adapter(Payments::PixProvider::ApiError.new("upstream unavailable", status: 503, code: "upstream_error")))
    result = success_result(provider: "asaas")
    allow(Payments::Providers::AsaasProvider).to receive(:new).and_return(succeeding_adapter(result))

    expect(process.provider).to eq("asaas")
    attempts = within_tenant(tenant, branch: branch) { PaymentAttempt.order(:started_at).to_a }
    expect(attempts.map(&:provider)).to eq(%w[validapay asaas])
    expect(attempts.map(&:status)).to eq(%w[failed succeeded])
    expect(attempts.first.error_code).to eq("upstream_error")
    expect(attempts.first.error_message).to include("upstream unavailable")
    expect(attempts.last.payment_integration).to eq(asaas)
  end

  it "fails over from Asaas to Pagar.me and then returns success" do
    create(:payment_route, payment_integration: asaas, payment_method: "pix", priority: 1)
    create(:payment_route, payment_integration: pagarme, payment_method: "pix", priority: 2)
    allow(Payments::Providers::AsaasProvider).to receive(:new)
      .and_return(failing_adapter(Payments::PixProvider::ApiError.new("rate limited", status: 429, code: "rate_limited")))
    result = success_result(provider: "pagarme")
    allow(Payments::Providers::PagarmeProvider).to receive(:new).and_return(succeeding_adapter(result))

    expect(process.provider).to eq("pagarme")
    attempts = within_tenant(tenant, branch: branch) { PaymentAttempt.order(:started_at).to_a }
    expect(attempts.map(&:provider)).to eq(%w[asaas pagarme])
    expect(attempts.map(&:status)).to eq(%w[failed succeeded])
  end

  it "does not fail over on a payload validation error" do
    create(:payment_route, payment_integration: asaas, payment_method: "pix", priority: 1)
    create(:payment_route, payment_integration: pagarme, payment_method: "pix", priority: 2)
    allow(Payments::Providers::AsaasProvider).to receive(:new)
      .and_return(failing_adapter(Payments::PixProvider::ApiError.new("invalid customer", status: 422, code: "invalid_customer")))
    expect(Payments::Providers::PagarmeProvider).not_to receive(:new)

    expect { process }.to raise_error(Payments::PixProvider::ApiError) do |error|
      expect(error.status).to eq(422)
      expect(error.code).to eq("invalid_customer")
    end
    attempts = within_tenant(tenant, branch: branch) { PaymentAttempt.order(:started_at).to_a }
    expect(attempts.map(&:status)).to eq(%w[failed])
  end

  it "raises the last availability error when every route fails" do
    create(:payment_route, payment_integration: asaas, payment_method: "pix", priority: 1)
    create(:payment_route, payment_integration: pagarme, payment_method: "pix", priority: 2)
    allow(Payments::Providers::AsaasProvider).to receive(:new)
      .and_return(failing_adapter(Payments::PixProvider::ApiError.new("asaas down", status: 503, code: "down")))
    allow(Payments::Providers::PagarmeProvider).to receive(:new)
      .and_return(failing_adapter(Payments::PixProvider::ApiError.new("pagarme down", status: 502, code: "down")))

    expect { process }.to raise_error(Payments::PixProvider::ApiError, /pagarme down/)
    within_tenant(tenant, branch: branch) do
      expect(PaymentAttempt.where(order_id: order.id).pluck(:provider, :status))
        .to eq([ [ "asaas", "failed" ], [ "pagarme", "failed" ] ])
    end
  end

  it "marks an ambiguous timeout as unknown and does not try a second provider" do
    create(:payment_route, payment_integration: validapay, payment_method: "pix", priority: 1)
    create(:payment_route, payment_integration: asaas, payment_method: "pix", priority: 2)
    allow(Payments::Providers::ValidapayProvider).to receive(:new)
      .and_return(failing_adapter(Payments::PixProvider::ApiError.new("timeout", code: "timeout", ambiguous: true)))
    expect(Payments::Providers::AsaasProvider).not_to receive(:new)

    expect { process }.to raise_error(Payments::PixProvider::ApiError) do |error|
      expect(error.ambiguous).to be(true)
    end
    attempt = within_tenant(tenant, branch: branch) { PaymentAttempt.order(:started_at).last }
    expect(attempt).to have_attributes(provider: "validapay", status: "unknown", error_code: "timeout")
  end

  it "opens the circuit after three availability failures, skips the provider while open, and recovers after cooldown" do
    ENV["PAYMENT_CIRCUIT_FAILURE_THRESHOLD"] = "3"
    ENV["PAYMENT_CIRCUIT_COOLDOWN_SECONDS"] = "60"
    create(:payment_route, payment_integration: asaas, payment_method: "pix", priority: 1)
    allow(Payments::Providers::AsaasProvider).to receive(:new)
      .and_return(failing_adapter(Payments::PixProvider::ApiError.new("asaas down", status: 503, code: "down")))

    3.times do
      expect { process }.to raise_error(Payments::PixProvider::ApiError)
    end
    expect(Payments::CircuitBreaker.state_for(asaas.id, provider: "asaas")["state"]).to eq("open")
    allow(Payments::Providers::AsaasProvider).to receive(:new).and_return(succeeding_adapter(success_result(provider: "asaas")))

    expect { process }.to raise_error(Payments::PixProvider::ConfigurationError)
    expect(Payments::Providers::AsaasProvider).to have_received(:new).exactly(3)

    travel 61.seconds do
      expect(process.provider).to eq("asaas")
    end
    expect(Payments::CircuitBreaker.state_for(asaas.id, provider: "asaas")["state"]).to eq("closed")
  end

  it "raises a configuration error when no route is configured in production" do
    allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))

    expect { process }.to raise_error(Payments::PixProvider::ConfigurationError, /No payment route configured/)
    expect(within_tenant(tenant, branch: branch) { PaymentAttempt.count }).to eq(0)
  end
end
