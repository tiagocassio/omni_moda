# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Webhooks payments Pix", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", name: "Loja Webhook Pix", payment_webhook_secret: "pix-secret") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let!(:order) { create(:order, tenant: tenant, branch: branch) }
  let!(:payment) do
    create(:pix_payment, order: order, tenant: tenant, branch: branch, status: "pending",
           external_reference: "PIX-HOOK-1", txid: "TXIDHOOK1")
  end

  before do
    host! "example.com"
    clear_enqueued_jobs
    Rails.cache.clear
  end

  def post_webhook(payload, token: "pix-secret", slug: "demo")
    post "/webhooks/payments/pix/#{slug}",
         params: payload.to_json,
         headers: { "CONTENT_TYPE" => "application/json", "X-Webhook-Token" => token.to_s }
  end

  it "enqueues a confirmation job for a paid payment and returns 200" do
    expect do
      post_webhook({ "external_reference" => payment.external_reference, "txid" => payment.txid, "status" => "paid" })
    end.to have_enqueued_job(Checkout::ConfirmPixPaymentJob).with(
      tenant_id: tenant.id, pix_payment_id: payment.id, external_reference: payment.external_reference,
      txid: payment.txid, payload: hash_including("status" => "paid")
    )

    expect(response).to have_http_status(:ok)
  end

  it "returns 200 without enqueueing for non-paid statuses" do
    expect do
      post_webhook({ "external_reference" => payment.external_reference, "status" => "pending" })
    end.not_to have_enqueued_job(Checkout::ConfirmPixPaymentJob)

    expect(response).to have_http_status(:ok)
  end

  it "returns 200 and does not enqueue again when the payment is already paid" do
    within_tenant(tenant, branch: branch) { payment.update!(status: "paid", paid_at: Time.current) }

    expect do
      post_webhook({ "external_reference" => payment.external_reference, "status" => "paid" })
    end.not_to have_enqueued_job(Checkout::ConfirmPixPaymentJob)

    expect(response).to have_http_status(:ok)
  end

  it "returns 403 for an invalid token and 404 for an unknown store" do
    post_webhook({ "external_reference" => payment.external_reference, "status" => "paid" }, token: "wrong")
    expect(response).to have_http_status(:forbidden)

    post_webhook({ "external_reference" => payment.external_reference, "status" => "paid" }, slug: "unknown")
    expect(response).to have_http_status(:not_found)
  end

  it "returns 400 for malformed or incomplete payloads and 404 for an unknown payment" do
    post "/webhooks/payments/pix/demo", params: "not-json",
         headers: { "CONTENT_TYPE" => "application/json", "X-Webhook-Token" => "pix-secret" }
    expect(response).to have_http_status(:bad_request)

    post_webhook({ "status" => "paid" })
    expect(response).to have_http_status(:bad_request)

    post_webhook({ "external_reference" => "PIX-UNKNOWN", "status" => "paid" })
    expect(response).to have_http_status(:not_found)
  end

  context "with ValidaPay provider" do
    let!(:validapay_tenant) do
      create(
        :tenant,
        slug: "validapay",
        name: "Loja ValidaPay",
        payment_provider: "validapay",
        validapay_webhook_secret: "validapay-secret"
      )
    end
    let(:validapay_branch) { within_tenant(validapay_tenant) { validapay_tenant.headquarters_branch } }
    let!(:validapay_order) { create(:order, tenant: validapay_tenant, branch: validapay_branch) }
    let!(:validapay_payment) do
      create(
        :pix_payment,
        order: validapay_order,
        tenant: validapay_tenant,
        branch: validapay_branch,
        status: "pending",
        provider: "validapay",
        external_reference: "PIX-VALIDAPAY-1",
        txid: "cha_validapay_1"
      )
    end

    def validapay_signature(raw_body, timestamp: (Time.current.to_f * 1000).to_i, secret: "validapay-secret")
      signature = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{raw_body}")
      { "X-Webhook-Signature" => "t=#{timestamp},v1=#{signature}" }
    end

    def post_validapay_webhook(payload, webhook_id: "evt-validapay-1", signature_headers: nil, slug: "validapay")
      raw_body = payload.to_json
      headers = {
        "CONTENT_TYPE" => "application/json",
        "X-Webhook-Event" => payload["event"].to_s,
        "X-Webhook-Id" => webhook_id
      }.merge(signature_headers || validapay_signature(raw_body))
      post "/webhooks/payments/pix/#{slug}", params: raw_body, headers: headers
    end

    let(:payment_success_payload) do
      {
        "event" => "payment.success",
        "status" => "PAID",
        "chargeId" => validapay_payment.txid,
        "metadata" => {
          "external_reference" => validapay_payment.external_reference,
          "order_id" => validapay_order.id,
          "order_code" => validapay_order.code
        }
      }
    end

    it "enqueues confirmation for a valid ValidaPay HMAC webhook and deduplicates retries" do
      expect do
        post_validapay_webhook(payment_success_payload)
      end.to have_enqueued_job(Checkout::ConfirmPixPaymentJob).with(
        tenant_id: validapay_tenant.id,
        pix_payment_id: validapay_payment.id,
        external_reference: validapay_payment.external_reference,
        txid: validapay_payment.txid,
        payload: hash_including("event" => "payment.success")
      ).exactly(1).times
      expect(response).to have_http_status(:ok)

      expect { post_validapay_webhook(payment_success_payload) }.not_to have_enqueued_job(Checkout::ConfirmPixPaymentJob)
      expect(response).to have_http_status(:ok)
    end

    it "finds the payment from metadata order_id when reference and txid are absent" do
      payload = {
        "event" => "payment.success",
        "status" => "PAID",
        "metadata" => { "order_id" => validapay_order.id, "order_code" => validapay_order.code }
      }

      expect do
        post_validapay_webhook(payload, webhook_id: "evt-order-only")
      end.to have_enqueued_job(Checkout::ConfirmPixPaymentJob).with(
        tenant_id: validapay_tenant.id,
        pix_payment_id: validapay_payment.id,
        external_reference: nil,
        txid: nil,
        payload: hash_including("event" => "payment.success")
      )
      expect(response).to have_http_status(:ok)
    end

    it "rejects invalid ValidaPay signatures with 403" do
      raw_body = payment_success_payload.to_json
      bad_headers = { "CONTENT_TYPE" => "application/json", "X-Webhook-Signature" => "t=#{Time.current.to_i},v1=deadbeef" }

      expect do
        post "/webhooks/payments/pix/validapay", params: raw_body, headers: bad_headers
      end.not_to have_enqueued_job(Checkout::ConfirmPixPaymentJob)
      expect(response).to have_http_status(:forbidden)
    end

    it "returns 200 without enqueueing unsupported ValidaPay events" do
      payload = { "event" => "refund.confirmed", "status" => "CONFIRMED", "chargeId" => validapay_payment.txid }
      raw_body = payload.to_json

      expect do
        post "/webhooks/payments/pix/validapay", params: raw_body,
             headers: { "CONTENT_TYPE" => "application/json", "X-Webhook-Id" => "evt-refund" }
             .merge(validapay_signature(raw_body))
      end.not_to have_enqueued_job(Checkout::ConfirmPixPaymentJob)
      expect(response).to have_http_status(:ok)
    end
  end
end
