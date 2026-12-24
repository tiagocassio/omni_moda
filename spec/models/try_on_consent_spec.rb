# frozen_string_literal: true

require "rails_helper"

RSpec.describe TryOnConsent, type: :model do
  let(:tenant) { create(:tenant, slug: "try-on-consent-store") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:conversation) { create(:conversation, tenant: tenant, branch: branch, external_user_id: "5511999991111") }

  it "is valid with supported channel, external user, version and grant time" do
    consent = build(:try_on_consent, tenant: tenant, branch: branch, conversation: conversation,
                                     channel: "whatsapp", external_user_id: "5511999991111")
    within_tenant(tenant, branch: branch) do
      expect(consent).to be_valid
      consent.save!
      expect(consent).to be_active
      expect(consent).not_to be_revoked
      expect(consent).not_to be_expired
    end
  end

  it "rejects invalid channels and missing required fields" do
    consent = build(:try_on_consent, tenant: tenant, branch: branch, channel: "email")
    within_tenant(tenant, branch: branch) do
      expect(consent).not_to be_valid
      expect(consent.errors[:channel]).to be_present
    end

    consent = TryOnConsent.new(tenant: tenant, branch: branch, channel: "storefront")
    within_tenant(tenant, branch: branch) do
      expect(consent).not_to be_valid
      expect(consent.errors[:external_user_id]).to be_present
      expect(consent.errors[:consent_version]).to be_present
      expect(consent.errors[:granted_at]).to be_present
    end
  end

  it "is inactive when revoked or expired" do
    revoked = create(:try_on_consent, :revoked, tenant: tenant, branch: branch)
    expired = create(:try_on_consent, :expired, tenant: tenant, branch: branch)

    within_tenant(tenant, branch: branch) do
      expect(revoked.active?).to be(false)
      expect(revoked.revoked?).to be(true)
      expect(expired.active?).to be(false)
      expect(expired.expired?).to be(true)
      expect(TryOnConsent.active).to be_empty
    end
  end

  it "rejects a conversation from another tenant or branch" do
    other_tenant = create(:tenant, slug: "try-on-consent-other")
    other_branch = within_tenant(other_tenant) { other_tenant.headquarters_branch }
    other_conversation = create(
      :conversation, tenant: other_tenant, branch: other_branch, external_user_id: "other-user"
    )
    consent = build(:try_on_consent, tenant: tenant, branch: branch, conversation: other_conversation)
    within_tenant(tenant, branch: branch) do
      expect(consent).not_to be_valid
      expect(consent.errors[:conversation]).to be_present
    end
  end
end
