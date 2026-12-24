require "rails_helper"

RSpec.describe Social::Commands::PinHighlight do
  let(:tenant) { create(:tenant) }
  let(:product) { create(:product, tenant: tenant, category: "Vestidos") }

  it "pins a published story as a highlight" do
    post = create(:social_post, :stories, :published, tenant: tenant, product: product)

    result = within_tenant(tenant) do
      CommandBus.dispatch(described_class, post: post)
    end

    expect(result.success).to be(true)
    expect(within_tenant(tenant) { post.reload.highlight_pinned_at }).to be_present
  end

  it "raises a typed transition error for non-story posts" do
    post = create(:social_post, :published, tenant: tenant, product: product, media_type: "image")

    within_tenant(tenant) do
      expect do
        described_class.call(post: post)
      end.to raise_error(Social::Errors::InvalidTransitionError) { |error| expect(error.code).to eq(:only_stories) }
    end
    expect(within_tenant(tenant) { post.reload.highlight_pinned_at }).to be_nil
  end
end
