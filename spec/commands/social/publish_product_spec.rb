require "rails_helper"

RSpec.describe Social::Commands::PublishProduct do
  let(:tenant) { create(:tenant, slug: "demo") }
  let(:product) { create(:product, tenant: tenant, category: "Vestidos") }

  around do |example|
    keys = %w[INSTAGRAM_STUB INSTAGRAM_GRAPH_BASE_URL]
    saved = keys.index_with { |key| ENV[key] }
    example.run
  ensure
    keys.each { |key| saved[key].nil? ? ENV.delete(key) : ENV[key] = saved[key] }
  end

  it "publishes a story in stub mode and returns the :published outcome" do
    post = create(:social_post, :stories, tenant: tenant, product: product, caption: nil)

    result = within_tenant(tenant) do
      CommandBus.dispatch(described_class, post: post, tenant: tenant)
    end

    expect(result.outcome).to eq(:published)
    within_tenant(tenant) do
      post.reload
      expect(post).to be_published
      expect(post.instagram_media_id).to start_with("stub_media_")
      expect(post.highlight_category).to eq("Vestidos")
    end
  end

  it "returns the :failed outcome when the media requirements are not met" do
    ENV["INSTAGRAM_STUB"] = "false"
    credentialed = create(:tenant, slug: "creds", instagram_user_id: "17841400000000000",
                                   instagram_access_token: "token")
    local_product = create(:product, tenant: credentialed, category: "Vestidos")
    post = create(:social_post, tenant: credentialed, product: local_product, media_type: "carousel",
                                caption: "Legenda")

    result = within_tenant(credentialed) do
      described_class.call(post: post, tenant: credentialed)
    end

    expect(result.outcome).to eq(:failed)
    within_tenant(credentialed) do
      post.reload
      expect(post).to be_failed
      expect(post.error_message).to eq("Um carrossel precisa de pelo menos 2 fotos.")
    end
  end
end
