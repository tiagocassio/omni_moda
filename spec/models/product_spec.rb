require "rails_helper"

RSpec.describe Product, type: :model do
  let(:tenant) { create(:tenant) }
  let(:other_tenant) { create(:tenant) }

  def attach_fixture(product, filename: "sample.png", content_type: "image/png")
    product.photos.attach(
      io: File.open(Rails.root.join("spec/fixtures/files", filename)),
      filename: filename,
      content_type: content_type
    )
    product
  end

  it "requires a name" do
    expect(build(:product, tenant: tenant, name: "  ")).not_to be_valid
  end

  it "generates a slug from the name" do
    product = create(:product, tenant: tenant, name: "Vestido Midi Floral")

    expect(product.slug).to eq("vestido-midi-floral")
  end

  it "adds a suffix when the generated slug is already taken in the tenant" do
    create(:product, tenant: tenant, name: "Vestido Midi")
    second = create(:product, tenant: tenant, name: "Vestido Midi")

    expect(second.slug).to eq("vestido-midi-2")
  end

  it "allows the same slug in another tenant" do
    create(:product, tenant: tenant, name: "Vestido Midi")
    other = create(:product, tenant: other_tenant, name: "Vestido Midi")

    expect(other.slug).to eq("vestido-midi")
  end

  it "rejects a duplicate slug in the same tenant" do
    create(:product, tenant: tenant, slug: "vestido-midi")
    duplicate = build(:product, tenant: tenant, slug: "vestido-midi")

    within_tenant(tenant) { expect(duplicate).not_to be_valid }
  end

  it "normalizes tags and parses the comma-separated form input" do
    product = create(:product, tenant: tenant, tags: [ " Verão", "festa", "verão", "" ])

    expect(product.tags).to eq(%w[verão festa])
    expect(product.tags_list).to eq("verão, festa")

    product.tags_list = " Festa, Inverno, festa "
    expect(product.tags).to eq(%w[festa inverno])
  end

  it "normalizes category and blanks it out" do
    expect(create(:product, tenant: tenant, category: "  Vestidos ").category).to eq("Vestidos")
    expect(create(:product, tenant: tenant, category: "  ").category).to be_nil
  end

  it "scopes active products" do
    active = create(:product, tenant: tenant)
    create(:product, :inactive, tenant: tenant)

    expect(within_tenant(tenant) { described_class.active.pluck(:id) }).to eq([ active.id ])
  end

  it "searches by name, category and SKU" do
    dress = create(:product, tenant: tenant, name: "Vestido Floral", category: "Vestidos")
    pants = create(:product, tenant: tenant, name: "Calça Jeans", category: "Calças")
    create(:product_variant, product: pants, sku: "CALCA-001")

    within_tenant(tenant) do
      expect(described_class.search("floral")).to contain_exactly(dress)
      expect(described_class.search("calças")).to contain_exactly(pants)
      expect(described_class.search("calca-001")).to contain_exactly(pants)
    end
  end

  describe "stock and price helpers" do
    let(:product) { create(:product, tenant: tenant) }

    before do
      create(:product_variant, product: product, price_cents: 12_990, stock_total: 3, stock_reserved: 1)
      create(:product_variant, product: product, price_cents: 15_990, stock_total: 2, stock_reserved: 2)
    end

    it "sums available stock across variants" do
      within_tenant(tenant) do
        expect(product.reload.available_stock).to eq(2)
        expect(product).to be_in_stock
      end
    end

    it "reports out of stock when every variant is fully reserved" do
      sold_out = create(:product, tenant: tenant)
      create(:product_variant, :sold_out, product: sold_out)

      within_tenant(tenant) do
        expect(sold_out.reload).not_to be_in_stock
        expect(sold_out.available_stock).to eq(0)
      end
    end

    it "formats the price range" do
      within_tenant(tenant) do
        expect(product.reload.price_range_brl).to eq("R$ 129,90 – R$ 159,90")
      end
    end
  end

  describe "embedding payload and callbacks" do
    it "builds a clean searchable text payload" do
      product = create(:product, tenant: tenant,
                       name: "Vestido Midi", description: "Tecido leve", category: "Vestidos", tags: %w[verão festa])

      expect(product.embedding_text).to eq(
        "name: Vestido Midi\ndescription: Tecido leve\ncategory: Vestidos\ntags: verão, festa"
      )
    end

    it "enqueues the embedding job when the product is created" do
      expect do
        create(:product, tenant: tenant, name: "Vestido Novo")
      end.to have_enqueued_job(Catalog::GenerateProductEmbeddingJob)
        .with(kind_of(Integer), tenant.id)
    end

    it "enqueues when embedding source fields change" do
      product = create(:product, tenant: tenant)
      clear_enqueued_jobs

      changes = { name: "Novo nome", description: "Nova descrição", category: "Nova categoria", tags: %w[novo] }
      changes.each do |field, value|
        expect do
          within_tenant(tenant) { product.update!(field => value) }
        end.to have_enqueued_job(Catalog::GenerateProductEmbeddingJob)
        clear_enqueued_jobs
      end
    end

    it "does not enqueue when only unrelated fields change" do
      product = create(:product, tenant: tenant)
      clear_enqueued_jobs

      expect do
        within_tenant(tenant) { product.update!(active: false) }
      end.not_to have_enqueued_job(Catalog::GenerateProductEmbeddingJob)
    end
  end

  describe "photos validation" do
    it "accepts JPEG, PNG and WebP images" do
      product = build(:product, tenant: tenant)
      attach_fixture(product)

      expect(product).to be_valid
    end

    it "rejects other content types" do
      product = build(:product, tenant: tenant)
      attach_fixture(product, filename: "sample.txt", content_type: "text/plain")

      expect(product).not_to be_valid
      expect(product.errors[:photos]).to include("deve ser uma imagem JPEG, PNG ou WebP")
    end

    it "rejects photos larger than 5 MB" do
      stub_const("Product::MAX_PHOTO_SIZE", 10.bytes)
      product = build(:product, tenant: tenant)
      attach_fixture(product)

      expect(product).not_to be_valid
      expect(product.errors[:photos]).to include("deve ter no máximo 5 MB")
    end
  end

  it "persists an embedding vector with the configured dimensions" do
    product = create(:product, tenant: tenant, name: "Vestido com Vetor")
    vector = Array.new(Ai::EmbeddingService.dimensions, 0.25)

    within_tenant(tenant) do
      product.update!(embedding: vector)
      expect(product.reload.embedding.size).to eq(Ai::EmbeddingService.dimensions)
    end
  end
end
