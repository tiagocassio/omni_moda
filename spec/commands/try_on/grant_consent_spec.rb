# frozen_string_literal: true

require "rails_helper"

RSpec.describe TryOn::Commands::GrantConsent do
  let(:tenant) { create(:tenant, slug: "try-on-grant-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:conversation) { create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511999992222") }

  it "creates a consent, syncs the conversation opt-in and records the outbox event" do
    freeze_time do
      result = within_tenant(tenant, branch: branch) do
        CommandBus.dispatch(
          described_class,
          tenant: tenant,
          branch: branch,
          conversation: conversation,
          channel: "whatsapp",
          external_user_id: "5511999992222",
          consent_version: "2026-01",
          ip_hash: "ip-hash",
          user_agent_hash: "ua-hash"
        )
      end

      expect(result.success).to be(true)
      consent = result.consent
      expect(consent).to be_persisted
      expect(consent.channel).to eq("whatsapp")
      expect(consent.consent_version).to eq("2026-01")
      expect(consent.granted_at).to be_within(1.second).of(Time.current)
      expect(consent.expires_at).to be_within(1.second).of(365.days.from_now)
      expect(consent).to be_active

      within_tenant(tenant, branch: branch) do
        expect(conversation.reload.opt_in_try_on_at).to be_within(1.second).of(Time.current)
        event = DomainEvent.find_by!(event_type: "try_on.consent_granted")
        expect(event.aggregate_type).to eq("TryOnConsent")
        expect(event.aggregate_id).to eq(consent.id)
        expect(event.branch_id).to eq(branch.id)
        expect(event.payload).to include("consent_id" => consent.id, "consent_version" => "2026-01")
        outbox = OutboxMessage.find_by!(event_type: "try_on.consent_granted")
        expect(outbox.topic).to eq("try-on-consent-granted")
        expect(outbox.payload["branch_id"]).to eq(branch.id)
      end
    end
  end

  it "updates an active consent instead of duplicating it" do
    within_tenant(tenant, branch: branch) do
      first = CommandBus.dispatch(described_class, tenant: tenant, branch: branch, channel: "storefront",
                                                  external_user_id: "visitor-1", consent_version: "1.0")
      second = CommandBus.dispatch(described_class, tenant: tenant, branch: branch, channel: "storefront",
                                                   external_user_id: "visitor-1", consent_version: "1.1")

      expect(first.success).to be(true)
      expect(second.success).to be(true)
      expect(TryOnConsent.where(external_user_id: "visitor-1").count).to eq(1)
      expect(second.consent.id).to eq(first.consent.id)
      expect(second.consent.consent_version).to eq("1.1")
      expect(DomainEvent.where(event_type: "try_on.consent_granted").count).to eq(2)
    end
  end

  it "rejects invalid channels and missing external user references" do
    within_tenant(tenant, branch: branch) do
      invalid = CommandBus.dispatch(described_class, tenant: tenant, branch: branch, channel: "email",
                                                  external_user_id: "visitor-1")
      missing = CommandBus.dispatch(described_class, tenant: tenant, branch: branch, channel: "storefront")

      expect(invalid.success).to be(false)
      expect(invalid.error).to include("channel")
      expect(missing.success).to be(false)
      expect(missing.error).to include("external user")
      expect(TryOnConsent.count).to eq(0)
    end
  end

  it "hashes raw IP and user agent without storing them" do
    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, tenant: tenant, branch: branch, channel: "storefront",
                                          external_user_id: "visitor-hash", ip: "203.0.113.10",
                                          user_agent: "OmniModaTest/1.0")
    end

    expect(result.success).to be(true)
    expect(result.consent.ip_hash).to eq(Digest::SHA256.hexdigest("203.0.113.10"))
    expect(result.consent.user_agent_hash).to eq(Digest::SHA256.hexdigest("OmniModaTest/1.0"))
  end
end
