# frozen_string_literal: true

require "rails_helper"

RSpec.describe "WhatsApp webhooks", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", whatsapp_driver: "wuzapi") }
  let!(:hq) { within_tenant(tenant) { tenant.headquarters_branch } }

  before do
    clear_enqueued_jobs
  end

  describe "POST /webhooks/whatsapp/wuzapi/:store_slug" do
    it "enqueues the incoming message job for the tenant headquarters branch" do
      payload = {
        event: "Message",
        data: {
          Info: { Chat: "5511999990000", Sender: "5511999990000", ID: "wamid-wuzapi-1" },
          Message: { conversation: "Olá!" }
        }
      }

      expect do
        post "/webhooks/whatsapp/wuzapi/demo",
             params: payload.to_json,
             headers: { "CONTENT_TYPE" => "application/json" }
      end.to have_enqueued_job(Messaging::ProcessIncomingMessageJob)

      expect(response).to have_http_status(:ok)
      expect(enqueued_jobs.last[:args].first).to include(
        "tenant_id" => tenant.id, "branch_id" => hq.id, "channel" => "whatsapp", "driver" => "wuzapi"
      )
    end

    it "returns not found for unknown stores" do
      expect do
        post "/webhooks/whatsapp/wuzapi/unknown-store",
             params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      end.not_to have_enqueued_job(Messaging::ProcessIncomingMessageJob)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /webhooks/whatsapp/meta/:store_slug" do
    it "returns the challenge when the webhook secret matches" do
      tenant.update!(whatsapp_webhook_secret: "meta-secret")

      get "/webhooks/whatsapp/meta/demo", params: {
        "hub.mode" => "subscribe",
        "hub.verify_token" => "meta-secret",
        "hub.challenge" => "meta-challenge"
      }

      expect(response).to have_http_status(:ok)
      expect(response.body).to eq("meta-challenge")
    end

    it "returns forbidden for an invalid verify token" do
      tenant.update!(whatsapp_webhook_secret: "meta-secret")

      get "/webhooks/whatsapp/meta/demo", params: {
        "hub.mode" => "subscribe",
        "hub.verify_token" => "wrong",
        "hub.challenge" => "meta-challenge"
      }

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "POST /webhooks/whatsapp/meta/:store_slug" do
    it "routes the job to the branch matching the phone number id and enqueues processing" do
      branch = create(:branch, tenant: tenant, name: "Filial Meta", slug: "filial-meta")
      OmniModa::TenantContext.with(tenant) { branch.update!(whatsapp_phone_number_id: "pn-123") }
      payload = {
        entry: [ {
          changes: [ {
            value: {
              metadata: { phone_number_id: "pn-123" },
              contacts: [ { wa_id: "5511888880000", profile: { name: "Beatriz" } } ],
              messages: [ {
                from: "5511888880000", id: "wamid-meta-webhook", timestamp: "1735000000",
                text: { body: "Bom dia" }
              } ]
            }
          } ]
        } ]
      }

      expect do
        post "/webhooks/whatsapp/meta/demo",
             params: payload.to_json,
             headers: { "CONTENT_TYPE" => "application/json" }
      end.to have_enqueued_job(Messaging::ProcessIncomingMessageJob)

      expect(response).to have_http_status(:ok)
      expect(enqueued_jobs.last[:args].first).to include(
        "tenant_id" => tenant.id, "branch_id" => branch.id, "channel" => "whatsapp", "driver" => "meta_cloud"
      )
    end

    it "returns not found for unknown stores" do
      post "/webhooks/whatsapp/meta/unknown-store",
           params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }

      expect(response).to have_http_status(:not_found)
    end
  end
end
