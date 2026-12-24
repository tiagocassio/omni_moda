# frozen_string_literal: true

require "rails_helper"

RSpec.describe TryOn::Commands::RevokeConsent do
  let(:tenant) { create(:tenant, slug: "try-on-revoke-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:conversation) { create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511999993333") }

  it "revokes the consent, clears conversation opt-in and records the outbox event" do
    consent = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(
        TryOn::Commands::GrantConsent,
        tenant: tenant, branch: branch, conversation: conversation, channel: "whatsapp",
        external_user_id: "5511999993333"
      ).consent
    end
    expect(within_tenant(tenant, branch: branch) { conversation.reload.opt_in_try_on_at }).to be_present

    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, consent: consent, tenant: tenant, branch: branch, conversation: conversation)
    end

    expect(result.success).to be(true)
    within_tenant(tenant, branch: branch) do
      expect(consent.reload.revoked_at).to be_present
      expect(consent).not_to be_active
      expect(conversation.reload.opt_in_try_on_at).to be_nil
      event = DomainEvent.find_by!(event_type: "try_on.consent_revoked")
      expect(event.aggregate_id).to eq(consent.id)
      expect(event.branch_id).to eq(branch.id)
      outbox = OutboxMessage.find_by!(event_type: "try_on.consent_revoked")
      expect(outbox.topic).to eq("try-on-consent-revoked")
    end
  end

  it "is idempotent when revoking an already revoked consent" do
    consent = create(:try_on_consent, :revoked, tenant: tenant, branch: branch)
    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, consent: consent, tenant: tenant, branch: branch)
    end

    expect(result.success).to be(true)
    within_tenant(tenant, branch: branch) do
      expect(DomainEvent.where(event_type: "try_on.consent_revoked").count).to eq(0)
    end
  end

  it "returns a failure when the consent does not exist" do
    result = within_tenant(tenant, branch: branch) do
      CommandBus.dispatch(described_class, consent_id: SecureRandom.uuid, tenant: tenant, branch: branch)
    end

    expect(result.success).to be(false)
    expect(result.error).to include("not found")
  end
end
