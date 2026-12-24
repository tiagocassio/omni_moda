# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Instagram webhooks", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", instagram_user_id: "1784") }
  let!(:hq) { within_tenant(tenant) { tenant.headquarters_branch } }

  before do
    clear_enqueued_jobs
  end

  def signature(secret, body)
    "sha256=#{OpenSSL::HMAC.hexdigest("SHA256", secret, body)}"
  end

  describe "GET /webhooks/instagram" do
    it "returns the hub challenge when the verify token matches" do
      tenant.update!(webhook_verify_token: "ig-verify-token")

      get "/webhooks/instagram", params: {
        "hub.mode" => "subscribe",
        "hub.verify_token" => "ig-verify-token",
        "hub.challenge" => "challenge-123"
      }

      expect(response).to have_http_status(:ok)
      expect(response.body).to eq("challenge-123")
    end

    it "returns forbidden for an invalid verify token" do
      tenant.update!(webhook_verify_token: "ig-verify-token")

      get "/webhooks/instagram", params: {
        "hub.mode" => "subscribe",
        "hub.verify_token" => "wrong-token",
        "hub.challenge" => "challenge-123"
      }

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "POST /webhooks/instagram" do
    it "enqueues processing immediately without creating records synchronously" do
      payload = {
        entry: [ {
          id: "1784",
          messaging: [ {
            sender: { id: "ig-sender-1", name: "Ana" },
            timestamp: 1_735_000_000_000,
            message: { mid: "mid-webhook-1", text: "Oi!" }
          } ]
        } ]
      }

      expect do
        post "/webhooks/instagram",
             params: payload.to_json,
             headers: { "CONTENT_TYPE" => "application/json", "ACCEPT" => "application/json" }
      end.to have_enqueued_job(Messaging::ProcessIncomingMessageJob)

      expect(response).to have_http_status(:ok)
      expect(enqueued_jobs.last[:args].first).to include(
        "tenant_id" => tenant.id, "branch_id" => hq.id, "channel" => "instagram"
      )
      within_tenant(tenant) do
        expect(Conversation.count).to eq(0)
        expect(Message.count).to eq(0)
      end
    end

    it "verifies the X-Hub-Signature-256 header when an app secret is configured" do
      tenant.update!(instagram_app_secret: "ig-app-secret")
      payload = { entry: [ { id: "1784", messaging: [] } ] }
      body = payload.to_json

      expect do
        post "/webhooks/instagram",
             params: body,
             headers: {
               "CONTENT_TYPE" => "application/json",
               "X-Hub-Signature-256" => signature("ig-app-secret", body)
             }
      end.to have_enqueued_job(Messaging::ProcessIncomingMessageJob)
      expect(response).to have_http_status(:ok)

      expect do
        post "/webhooks/instagram",
             params: body,
             headers: {
               "CONTENT_TYPE" => "application/json",
               "X-Hub-Signature-256" => "sha256=invalid"
             }
      end.not_to have_enqueued_job(Messaging::ProcessIncomingMessageJob)
      expect(response).to have_http_status(:forbidden)
    end

    it "acknowledges unknown Instagram accounts without enqueuing" do
      payload = { entry: [ { id: "unknown-ig-account", messaging: [] } ] }

      expect do
        post "/webhooks/instagram",
             params: payload.to_json,
             headers: { "CONTENT_TYPE" => "application/json" }
      end.not_to have_enqueued_job(Messaging::ProcessIncomingMessageJob)

      expect(response).to have_http_status(:ok)
    end

    it "returns bad request for invalid JSON" do
      post "/webhooks/instagram", params: "{invalid", headers: { "CONTENT_TYPE" => "application/json" }

      expect(response).to have_http_status(:bad_request)
    end
  end
end
