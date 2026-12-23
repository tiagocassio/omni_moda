require "rails_helper"

RSpec.describe ProductVariant, type: :model do
  let(:tenant) { create(:tenant) }
  let(:other_tenant) { create(:tenant) }
  let(:product) { create(:product, tenant: tenant) }

  it "normalizes the SKU to uppercase and strips color and size" do
    variant = create(:product_variant, product: product, sku: " vest-001 ", color: " Preto ", size: " M ")

    expect(variant.sku).to eq("VEST-001")
    expect(variant.color).to eq("Preto")
    expect(variant.size).to eq("M")
  end

  it "requires a SKU" do
    expect(build(:product_variant, product: product, sku: " ")).not_to be_valid
  end

  it "enforces SKU uniqueness inside the tenant" do
    create(:product_variant, product: product, sku: "VEST-001")
    duplicate = build(:product_variant, product: product, sku: "vest-001")

    within_tenant(tenant) do
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:sku]).to be_present
    end
  end

  it "allows the same SKU in another tenant" do
    create(:product_variant, product: product, sku: "VEST-001")
    other_product = create(:product, tenant: other_tenant)
    other_variant = create(:product_variant, product: other_product, sku: "VEST-001")

    expect(other_variant).to be_persisted
  end

  describe "stock" do
    it "computes available stock from total minus reserved" do
      variant = create(:product_variant, product: product, stock_total: 10, stock_reserved: 3)

      expect(variant.available_stock).to eq(7)
      expect(variant).to be_in_stock
    end

    it "is out of stock when total equals reserved" do
      variant = create(:product_variant, product: product, stock_total: 4, stock_reserved: 4)

      expect(variant.available_stock).to eq(0)
      expect(variant).not_to be_in_stock
    end

    it "rejects reserved stock greater than total" do
      variant = build(:product_variant, product: product, stock_total: 2, stock_reserved: 3)

      expect(variant).not_to be_valid
      expect(variant.errors[:stock_reserved]).to include("não pode ser maior que o estoque total")
    end

    it "rejects negative stock values" do
      expect(build(:product_variant, product: product, stock_total: -1)).not_to be_valid
      expect(build(:product_variant, product: product, stock_reserved: -1)).not_to be_valid
    end

    it "enforces the check constraint in the database" do
      variant = create(:product_variant, product: product, stock_total: 2, stock_reserved: 1)

      expect do
        within_tenant(tenant) { variant.update_column(:stock_reserved, 5) }
      end.to raise_error(ActiveRecord::StatementInvalid, /product_variants_stock_reserved_within_total/)
    end

    it "registers non-negative stock check constraints in the database" do
      names = ActiveRecord::Base.connection.check_constraints(:product_variants).map(&:name)

      expect(names).to include(
        "product_variants_stock_reserved_within_total",
        "product_variants_stock_total_non_negative",
        "product_variants_stock_reserved_non_negative",
        "product_variants_price_cents_non_negative"
      )
    end

    it "enforces non-negative stock in the database" do
      variant = create(:product_variant, product: product, stock_total: 2, stock_reserved: 0)

      expect do
        within_tenant(tenant) { variant.update_column(:stock_total, -1) }
      end.to raise_error(ActiveRecord::StatementInvalid, /check constraint/i)
    end

    it "scopes in-stock variants" do
      available = create(:product_variant, product: product, stock_total: 2, stock_reserved: 0)
      sold_out = create(:product_variant, :sold_out, product: product)

      within_tenant(tenant) do
        expect(described_class.in_stock).to contain_exactly(available)
        expect(described_class.in_stock).not_to include(sold_out)
      end
    end
  end

  describe "price" do
    it "parses Brazilian formatted prices" do
      variant = build(:product_variant, product: product)

      variant.price = "1.299,90"
      expect(variant.price_cents).to eq(129_990)

      variant.price = "129,90"
      expect(variant.price_cents).to eq(12_990)

      variant.price = "129.90"
      expect(variant.price_cents).to eq(12_990)

      variant.price = "129"
      expect(variant.price_cents).to eq(12_900)
    end

    it "leaves price_cents empty for blank or invalid input" do
      variant = build(:product_variant, product: product)
      variant.price = "abc"

      expect(variant.price_cents).to be_nil
      expect(variant).not_to be_valid
    end

    it "formats the price in Brazilian reais" do
      expect(build(:product_variant, price_cents: 129_990).price_brl).to eq("R$ 1.299,90")
      expect(build(:product_variant, price_cents: 5_050).price_brl).to eq("R$ 50,50")
    end

    it "rejects negative prices" do
      expect(build(:product_variant, product: product, price_cents: -1)).not_to be_valid
    end
  end

  it "rejects a product from another tenant" do
    other_product = create(:product, tenant: other_tenant)
    variant = build(:product_variant, tenant: tenant, product: other_product)

    expect(variant).not_to be_valid
    expect(variant.errors[:product]).to include("deve pertencer à mesma loja")
  end
end
