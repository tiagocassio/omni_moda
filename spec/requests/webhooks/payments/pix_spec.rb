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
end
