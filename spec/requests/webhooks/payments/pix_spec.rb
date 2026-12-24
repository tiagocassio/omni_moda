# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Pix payment webhooks", type: :request do
  let!(:stub_integration) do
    create(:payment_integration, :stub, active: true, credentials: { "webhook_secret" => "pix-secret" })
  end
  let!(:tenant) { create(:tenant, slug: "demo", name: "Loja Webhook Pix") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let!(:order) { create(:order, tenant: tenant, branch: branch, total_cents: 12_990) }
  let!(:pix_payment) do
    create(
      :pix_payment,
      tenant: tenant,
      branch: branch,
      order: order,
      provider: "stub",
      external_reference: "PIX-REF-1",
      transaction_id: "TXID-1",
      amount_cents: 12_990,
      status: "pending"
    )
  end

  before do
    Rails.cache.clear
  end

  def post_stub_webhook(payload, webhook_id: "evt-1", token: "pix-secret", slug: "demo")
    raw_body = payload.to_json
    headers = {
      "CONTENT_TYPE" => "application/json",
      "X-Webhook-Id" => webhook_id,
      "X-Webhook-Token" => token
    }
    post "/webhooks/payments/stub/#{slug}", params: raw_body, headers: headers
  end

  def post_signed_json(path, payload, headers: {})
    post path, params: payload.to_json, headers: { "CONTENT_TYPE" => "application/json" }.merge(headers)
  end

  it "confirms a pending Pix payment via the processing job" do
    payload = {
      "event" => "payment.success",
      "status" => "paid",
      "external_reference" => pix_payment.external_reference,
      "transaction_id" => pix_payment.transaction_id,
      "metadata" => { "order_id" => order.id }
    }

    assert_enqueued_with(job: Checkout::ConfirmPixPaymentJob) do
      post_stub_webhook(payload)
    end

    expect(response).to have_http_status(:ok)
    expect(enqueued_jobs.last[:args].first).to include(
      "tenant_id" => tenant.id,
      "pix_payment_id" => pix_payment.id,
      "external_reference" => pix_payment.external_reference,
      "transaction_id" => pix_payment.transaction_id
    )
    within_tenant(tenant) { expect(pix_payment.reload.status).to eq("pending") }
  end

  it "accepts a signed HMAC payload" do
    payload = { "status" => "paid", "transaction_id" => pix_payment.transaction_id }
    raw_body = payload.to_json
    signature = "sha256=#{OpenSSL::HMAC.hexdigest("SHA256", "pix-secret", raw_body)}"
    assert_enqueued_jobs 1, only: Checkout::ConfirmPixPaymentJob do
      post "/webhooks/payments/stub/demo", params: raw_body,
           headers: { "CONTENT_TYPE" => "application/json", "X-Pix-Signature" => signature }
    end
    expect(response).to have_http_status(:ok)
  end

  it "ignores non-paid status updates without enqueuing confirmation" do
    expect do
      post_stub_webhook({ "status" => "pending", "external_reference" => pix_payment.external_reference })
    end.not_to have_enqueued_job(Checkout::ConfirmPixPaymentJob)
    expect(response).to have_http_status(:ok)
  end

  it "rejects invalid webhook credentials" do
    expect do
      post_stub_webhook({ "status" => "paid", "transaction_id" => pix_payment.transaction_id }, token: "wrong-secret")
    end.not_to have_enqueued_job(Checkout::ConfirmPixPaymentJob)
    expect(response).to have_http_status(:forbidden)
  end

  it "returns 400 for malformed JSON" do
    post "/webhooks/payments/stub/demo", params: "not-json",
         headers: { "CONTENT_TYPE" => "application/json", "X-Webhook-Token" => "pix-secret" }
    expect(response).to have_http_status(:bad_request)
  end

  it "returns 400 when the payload has no identifiable payment" do
    post_stub_webhook({ "event" => "payment.success", "status" => "paid" })
    expect(response).to have_http_status(:bad_request)
  end

  it "returns 404 when the payment is unknown" do
    post_stub_webhook({ "status" => "paid", "external_reference" => "unknown-ref" })
    expect(response).to have_http_status(:not_found)
  end

  it "returns 404 for an unknown provider or a provider without a global integration" do
    payload = { "status" => "paid", "external_reference" => pix_payment.external_reference }
    post_signed_json("/webhooks/payments/unknown-provider/demo", payload)
    expect(response).to have_http_status(:not_found)

    stub_integration.destroy!
    post_signed_json("/webhooks/payments/stub/demo", payload, headers: { "X-Webhook-Token" => "pix-secret" })
    expect(response).to have_http_status(:not_found)
  end

  it "deduplicates repeated deliveries with the same webhook id" do
    payload = { "status" => "paid", "transaction_id" => pix_payment.transaction_id }
    assert_enqueued_jobs 1, only: Checkout::ConfirmPixPaymentJob do
      post_stub_webhook(payload, webhook_id: "evt-duplicate")
      post_stub_webhook(payload, webhook_id: "evt-duplicate")
    end
    expect(response).to have_http_status(:ok)
  end

  context "with the ValidaPay global integration" do
    let!(:validapay_integration) do
      create(
        :payment_integration,
        provider: "validapay",
        active: true,
        credentials: { "client_id" => "client-validapay", "client_secret" => "secret", "webhook_secret" => "validapay-secret" }
      )
    end
    let!(:validapay_tenant) { create(:tenant, slug: "validapay", name: "Loja ValidaPay") }
    let(:validapay_branch) { within_tenant(validapay_tenant) { validapay_tenant.headquarters_branch } }
    let!(:validapay_order) { create(:order, tenant: validapay_tenant, branch: validapay_branch, total_cents: 9_990) }
    let!(:validapay_payment) do
      create(
        :pix_payment,
        order: validapay_order,
        tenant: validapay_tenant,
        branch: validapay_branch,
        provider: "validapay",
        external_reference: "PIX-VALIDAPAY-1",
        transaction_id: "cha_validapay_1",
        amount_cents: 9_990,
        status: "pending"
      )
    end

    def validapay_signature(raw_body, timestamp: (Time.current.to_f * 1000).to_i, secret: "validapay-secret")
      digest = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{raw_body}")
      { "X-Webhook-Signature" => "t=#{timestamp},v1=#{digest}" }
    end

    def post_validapay_webhook(payload, webhook_id: "evt-validapay-1", signature_headers: nil, slug: "validapay")
      raw_body = payload.to_json
      headers = {
        "CONTENT_TYPE" => "application/json",
        "X-Webhook-Id" => webhook_id
      }.merge(signature_headers || validapay_signature(raw_body))
      post "/webhooks/payments/validapay/#{slug}", params: raw_body, headers: headers
    end

    it "confirms a ValidaPay Pix payment with a valid composite signature" do
      payload = {
        "event" => "payment.success",
        "chargeId" => validapay_payment.transaction_id,
        "paymentId" => "pay_1",
        "status" => "PAID",
        "paymentMethod" => "PIX",
        "metadata" => {
          "external_reference" => validapay_payment.external_reference,
          "order_id" => validapay_order.id,
          "order_code" => validapay_order.code
        }
      }

      assert_enqueued_with(job: Checkout::ConfirmPixPaymentJob) do
        post_validapay_webhook(payload)
      end

      expect(response).to have_http_status(:ok)
      expect(enqueued_jobs.last[:args].first).to include(
        "tenant_id" => validapay_tenant.id,
        "pix_payment_id" => validapay_payment.id,
        "external_reference" => validapay_payment.external_reference,
        "transaction_id" => validapay_payment.transaction_id
      )
    end

    it "finds a ValidaPay payment using only order metadata" do
      payload = {
        "event" => "payment.success",
        "status" => "PAID",
        "metadata" => { "order_id" => validapay_order.id, "order_code" => validapay_order.code }
      }

      assert_enqueued_with(job: Checkout::ConfirmPixPaymentJob) do
        post_validapay_webhook(payload, webhook_id: "evt-order-only")
      end

      expect(enqueued_jobs.last[:args].first).to include("pix_payment_id" => validapay_payment.id)
    end

    it "returns 403 for an invalid ValidaPay signature" do
      raw_body = { "event" => "payment.success", "chargeId" => validapay_payment.transaction_id }.to_json
      bad_headers = {
        "CONTENT_TYPE" => "application/json",
        "X-Webhook-Signature" => "t=#{Time.current.to_i},v1=deadbeef"
      }
      expect do
        post "/webhooks/payments/validapay/validapay", params: raw_body, headers: bad_headers
      end.not_to have_enqueued_job(Checkout::ConfirmPixPaymentJob)
      expect(response).to have_http_status(:forbidden)
    end

    it "ignores non-success ValidaPay events" do
      payload = { "event" => "refund.confirmed", "status" => "CONFIRMED", "chargeId" => validapay_payment.transaction_id }
      raw_body = payload.to_json
      expect do
        post "/webhooks/payments/validapay/validapay", params: raw_body,
             headers: { "CONTENT_TYPE" => "application/json" }.merge(validapay_signature(raw_body))
      end.not_to have_enqueued_job(Checkout::ConfirmPixPaymentJob)
      expect(response).to have_http_status(:ok)
    end
  end
end
