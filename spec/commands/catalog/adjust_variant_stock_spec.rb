require "rails_helper"

RSpec.describe Catalog::Commands::AdjustVariantStock do
  let(:tenant) { create(:tenant) }
  let(:product) { create(:product, tenant: tenant) }
  let!(:variant) { create(:product_variant, product: product, stock_total: 4, stock_reserved: 1) }

  it "updates the stock total inside the tenant scope" do
    result = within_tenant(tenant) do
      CommandBus.dispatch(described_class, variant: variant, stock_total: "9")
    end

    expect(result.success).to be(true)
    expect(within_tenant(tenant) { variant.reload.stock_total }).to eq(9)
  end

  it "returns a failed result when the stock violates validations" do
    result = within_tenant(tenant) do
      described_class.call(variant: variant, stock_total: "-3")
    end

    expect(result.success).to be(false)
    expect(result.variant.errors[:stock_total]).to be_present
    expect(within_tenant(tenant) { variant.reload.stock_total }).to eq(4)
  end

  it "raises a typed error when the value is not an integer" do
    within_tenant(tenant) do
      expect do
        described_class.call(variant: variant, stock_total: "abc")
      end.to raise_error(Catalog::Errors::InvalidStockError) do |error|
        expect(error.code).to eq(:invalid_value)
      end
    end
  end
end
