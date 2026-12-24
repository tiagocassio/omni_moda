# frozen_string_literal: true

require "rails_helper"

RSpec.describe Branch, type: :model do
  let(:tenant) { create(:tenant) }

  it "creates a default headquarters branch when the tenant is created" do
    within_tenant(tenant) do
      headquarters = tenant.headquarters_branch

      expect(headquarters).to be_present
      expect(headquarters).to be_headquarters
      expect(headquarters).to be_active
      expect(headquarters.code).to eq("HQ")
      expect(headquarters.slug).to eq(tenant.slug)
    end
  end

  it "normalizes identity fields and derives a slug" do
    branch = within_tenant(tenant) do
      described_class.create!(
        tenant: tenant,
        name: "Filial Centro",
        slug: nil,
        code: "ctr",
        whatsapp_phone: "(11) 98888-7777",
        instagram_handle: "@FilialCentro"
      )
    end

    expect(branch.slug).to eq("filial-centro")
    expect(branch.code).to eq("CTR")
    expect(branch.whatsapp_phone).to eq("11988887777")
    expect(branch.instagram_handle).to eq("filialcentro")
  end

  it "enforces slug uniqueness inside a tenant" do
    within_tenant(tenant) do
      described_class.create!(tenant: tenant, name: "Centro", slug: "centro")
      duplicate = described_class.new(tenant: tenant, name: "Centro 2", slug: "centro")

      expect(duplicate).not_to be_valid
    end
  end

  it "validates booleans" do
    within_tenant(tenant) do
      branch = described_class.new(tenant: tenant, name: "Teste", slug: "teste", active: nil, is_headquarters: nil)

      expect(branch).not_to be_valid
      expect(branch.errors[:active]).to be_present
      expect(branch.errors[:is_headquarters]).to be_present
    end
  end

  it "stores receiving Pix and bank configuration encrypted at rest" do
    within_tenant(tenant) do
      branch = tenant.headquarters_branch
      branch.update!(
        payment_settings: {
          "pix_key_type" => "cnpj",
          "pix_key" => "12345678000199",
          "bank" => { "bank_code" => "001", "agency" => "0001", "account" => "12345-6", "holder_name" => "Loja Exemplo" }
        }
      )
      raw = branch.reload.read_attribute_before_type_cast(:payment_settings)

      expect(raw).not_to include("12345678000199", "12345-6", "Loja Exemplo")
      expect(branch.payment_settings).to include(
        "pix_key_type" => "cnpj", "pix_key" => "12345678000199",
        "bank" => include("bank_code" => "001", "account" => "12345-6")
      )
      expect(branch.inspect).not_to include("12345678000199", "12345-6")
    end
  end
end
