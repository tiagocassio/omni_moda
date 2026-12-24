# frozen_string_literal: true

require "rails_helper"

RSpec.describe Conversation, type: :model do
  let(:tenant) { create(:tenant) }
  let(:branch) { create(:branch, tenant: tenant) }

  it "requires an external user id" do
    conversation = build(:conversation, tenant: tenant, branch: branch, external_user_id: "")

    within_tenant(tenant) do
      expect(conversation).not_to be_valid
      expect(conversation.errors[:external_user_id]).to be_present
    end
  end

  it "enforces unique external user ids per tenant and channel" do
    existing = create(:conversation, tenant: tenant, branch: branch, channel: "whatsapp", external_user_id: "user-1")
    duplicate = build(:conversation, tenant: tenant, branch: branch, channel: "whatsapp", external_user_id: "user-1")
    other_channel = build(:conversation, :instagram, tenant: tenant, branch: branch, external_user_id: "user-1")

    within_tenant(tenant) do
      expect(existing).to be_persisted
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:external_user_id]).to be_present
      expect(other_channel).to be_valid
    end
  end

  it "validates the status allowlist" do
    conversation = build(:conversation, tenant: tenant, branch: branch, status: "pending")

    within_tenant(tenant) do
      expect(conversation).not_to be_valid
      expect(conversation.errors[:status]).to be_present
    end
  end

  it "rejects a product variant from another branch" do
    other_branch = create(:branch, tenant: tenant)
    product = create(:product, tenant: tenant)
    variant = create(:product_variant, product: product, branch: other_branch, sku: "OTHER-BRANCH")
    conversation = build(:conversation, tenant: tenant, branch: branch, product_variant: variant, product: product)

    within_tenant(tenant) do
      expect(conversation).not_to be_valid
      expect(conversation.errors[:product_variant]).to be_present
    end
  end

  it "exposes display name and SKU badges" do
    product = create(:product, tenant: tenant)
    variant = create(:product_variant, product: product, branch: branch, sku: "SKU-123")
    conversation = create(:conversation, tenant: tenant, branch: branch, product: product,
                          product_variant: variant, customer_name: "Ana", opt_in_try_on_at: Time.current)

    expect(conversation.display_name).to eq("Ana")
    expect(conversation.sku).to eq("SKU-123")
    expect(conversation.opt_in_try_on_at).to be_present
  end
end
