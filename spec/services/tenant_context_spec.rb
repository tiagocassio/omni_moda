require "rails_helper"

RSpec.describe TenantContext do
  let(:tenant_a) { create(:tenant, slug: "store-a") }
  let(:tenant_b) { create(:tenant, slug: "store-b") }

  it "sets Current.tenant inside the block and restores it afterwards" do
    outer = Current.tenant

    described_class.with_tenant(tenant_a) do
      expect(Current.tenant).to eq(tenant_a)
      expect(described_class.current_tenant_id).to eq(tenant_a.id)
    end

    expect(Current.tenant).to eq(outer)
    expect(described_class.current_tenant_id).to be_nil
  end

  it "supports nested tenant contexts" do
    described_class.with_tenant(tenant_a) do
      described_class.with_tenant(tenant_b) do
        expect(described_class.current_tenant_id).to eq(tenant_b.id)
      end

      expect(described_class.current_tenant_id).to eq(tenant_a.id)
      expect(Current.tenant).to eq(tenant_a)
    end
  end

  it "requires a tenant" do
    expect { described_class.with_tenant(nil) { :unused } }.to raise_error(ArgumentError)
  end
end
