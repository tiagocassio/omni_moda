require "rails_helper"

RSpec.describe OmniModa::TenantContext do
  let(:tenant_a) { create(:tenant, slug: "store-a") }
  let(:tenant_b) { create(:tenant, slug: "store-b") }

  def session_tenant_setting
    ActiveRecord::Base.connection.select_value("SELECT current_setting('app.current_tenant_id', true)")
  end

  it "sets Current.tenant and the PostgreSQL session setting inside the block" do
    outer = Current.tenant

    described_class.with(tenant_a) do
      expect(Current.tenant).to eq(tenant_a)
      expect(described_class.current).to eq(OmniModa::TenantScope.new(tenant_id: tenant_a.id))
      expect(described_class.current_tenant_id).to eq(tenant_a.id)
      expect(session_tenant_setting.to_s).to eq(tenant_a.id.to_s)
    end

    expect(Current.tenant).to eq(outer)
    expect(described_class.current).to be_nil
    expect(session_tenant_setting).to be_blank
  end

  it "supports nested tenant contexts" do
    described_class.with(tenant_a) do
      described_class.with(tenant_b) do
        expect(described_class.current_tenant_id).to eq(tenant_b.id)
        expect(session_tenant_setting.to_s).to eq(tenant_b.id.to_s)
      end

      expect(described_class.current_tenant_id).to eq(tenant_a.id)
      expect(Current.tenant).to eq(tenant_a)
      expect(session_tenant_setting.to_s).to eq(tenant_a.id.to_s)
    end
  end

  it "requires a tenant" do
    expect { described_class.with(nil) { :unused } }.to raise_error(ArgumentError)
  end

  it "restores the previous setting when the block raises" do
    expect do
      described_class.with(tenant_a) { raise "boom" }
    end.to raise_error("boom")

    expect(described_class.current_tenant_id).to be_nil
    expect(session_tenant_setting).to be_blank
  end
end
