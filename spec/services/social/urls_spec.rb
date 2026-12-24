require "rails_helper"

RSpec.describe Social::Urls do
  around do |example|
    keys = %w[STOREFRONT_BASE_URL APP_BASE_URL MEDIA_BASE_URL]
    saved = keys.index_with { |key| ENV[key] }
    keys.each { |key| ENV.delete(key) }
    example.run
  ensure
    keys.each { |key| saved[key].nil? ? ENV.delete(key) : ENV[key] = saved[key] }
  end

  it "builds the storefront URL on the root domain" do
    ENV["STOREFRONT_BASE_URL"] = "https://lojinha.com.br/"
    tenant = build(:tenant, slug: "demo")

    expect(described_class.storefront(tenant)).to eq("https://lojinha.com.br/s/demo")
  end

  it "falls back to APP_BASE_URL and then to the local development URL" do
    tenant = build(:tenant, slug: "demo")

    expect(described_class.storefront(tenant)).to eq("http://localhost:3001/s/demo")

    ENV["APP_BASE_URL"] = "https://app.example.test"
    expect(described_class.storefront(tenant)).to eq("https://app.example.test/s/demo")
  end

  it "requires a public base URL in production" do
    allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))

    expect { described_class.base_url }.to raise_error(described_class::ConfigurationError)
  end

  it "builds an Active Storage blob URL using MEDIA_BASE_URL" do
    ENV["STOREFRONT_BASE_URL"] = "http://localhost:3001"
    ENV["MEDIA_BASE_URL"] = "https://media.example.test"
    tenant = create(:tenant, slug: "demo")
    product = create(:product, tenant: tenant)

    within_tenant(tenant) do
      product.photos.attach(
        io: File.open(Rails.root.join("spec/fixtures/files/sample.png")),
        filename: "sample.png", content_type: "image/png"
      )
      url = described_class.media_url(product.photos.attachments.first)

      expect(url).to start_with("https://media.example.test/rails/active_storage/blobs/redirect/")
      expect(url).to end_with("/sample.png")
    end
  end
end
