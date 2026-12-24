# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Checkout Pix failover and ambiguous timeout", type: :model do
  let(:tenant) { create(:tenant, slug: "checkout-failover-store", name: "Loja Failover") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Failover") }
  let(:variant) do
    create(:product_variant, product: product, tenant: tenant, branch: branch, sku: "PIX-FAIL-001",
           price_cents: 14_990, stock_total: 5, stock_reserved: 0)
  end
  let(:conversation) do
    create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511888880001",
           customer_name: "Ana Failover", channel: "whatsapp")
  end
  let!(:validapay) { create(:payment_integration, provider: "validapay", active: true) }
  let!(:asaas) { create(:payment_integration, provider: "asaas", active: true) }

  before do
    Rails.cache.clear
    create(:payment_route, payment_integration: validapay, payment_method: "pix", priority: 1)
    create(:payment_route, payment_integration: asaas, payment_method: "pix", priority: 2)
  end

  def dispatch(idempotency_key: SecureRandom.uuid)
    within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(
        Checkout::Commands::CreateOrderWithPix,
        product_variant: variant,
        tenant: tenant,
        branch: branch,
        conversation: conversation,
        quantity: 1,
        customer_name: "Ana Failover",
        customer_contact: "5511888880001",
        channel: "storefront",
        idempotency_key: idempotency_key
      )
    end
  end

  def adapter_raising(error)
    double("adapter").tap do |adapter|
      allow(adapter).to receive(:create_pix_charge).and_raise(error)
    end
  end

  def adapter_returning(result)
    double("adapter").tap do |adapter|
      allow(adapter).to receive(:create_pix_charge).and_return(result)
    end
  end

  it "creates the payment with the fallback provider and links the winning attempt" do
    allow(Payments::Providers::ValidapayProvider).to receive(:new)
      .and_return(adapter_raising(Payments::PixProvider::ApiError.new("offline", status: 503, code: "upstream_error")))
    result_value = Payments::PixProvider::Result.new(
      success: true, provider: "asaas", external_reference: "PIX-ASAAS-1", transaction_id: "TX-ASAAS-1",
      qr_code_payload: "000201asaas", qr_code_url: nil, expires_at: 15.minutes.from_now,
      raw_payload: { "amount_cents" => 14_990 }, error: nil
    )
    allow(Payments::Providers::AsaasProvider).to receive(:new).and_return(adapter_returning(result_value))

    result = dispatch

    expect(result.success).to be(true)
    expect(result.pix_payment.provider).to eq("asaas")
    expect(result.pix_payment.external_reference).to eq("PIX-ASAAS-1")
    within_tenant(tenant, branch: branch) do
      attempts = PaymentAttempt.where(order_id: result.order.id).order(:started_at).to_a
      expect(attempts.map(&:provider)).to eq(%w[validapay asaas])
      expect(attempts.map(&:status)).to eq(%w[failed succeeded])
      expect(attempts.last.pix_payment_id).to eq(result.pix_payment.id)
      expect(result.pix_payment.winning_attempt.id).to eq(attempts.last.id)
    end
  end

  it "marks an ambiguous timeout unknown, does not fail over, and enqueues reconciliation" do
    allow(Payments::Providers::ValidapayProvider).to receive(:new)
      .and_return(adapter_raising(Payments::PixProvider::ApiError.new("read timeout", code: "timeout", ambiguous: true)))
    expect(Payments::Providers::AsaasProvider).not_to receive(:new)

    result = nil
    expect do
      result = dispatch
    end.to have_enqueued_job(Payments::ReconcileAttemptJob)

    expect(result.success).to be(false)
    expect(result.error).to eq("read timeout")
    expect(result.pix_payment).to be_nil
    attempt = within_tenant(tenant, branch: branch) { PaymentAttempt.order(:started_at).last }
    expect(attempt).to have_attributes(provider: "validapay", status: "unknown", error_code: "timeout")
    expect(attempt.order_id).to eq(within_tenant(tenant, scope: "tenant") { Order.order(:created_at).last.id })
    expect(enqueued_jobs.any? { |job| job[:job] == Payments::ReconcileAttemptJob }).to be(true)
    enqueued = enqueued_jobs.find { |job| job[:job] == Payments::ReconcileAttemptJob }[:args].first
    expect(enqueued).to include("tenant_id" => tenant.id, "attempt_id" => attempt.id)
  end
end
