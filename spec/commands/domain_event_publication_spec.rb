# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Command domain event publication" do
  let(:tenant) { create(:tenant) }
  let(:product) { build(:product, tenant: tenant) }

  it "publishes product-created through the outbox when a product is created" do
    within_tenant(tenant) do
      result = CommandBus.dispatch(Catalog::Commands::CreateProduct, product: product, tenant: tenant)

      expect(result.success).to be(true)
      event = DomainEvent.find_by!(event_type: OmniModa::KafkaTopics::PRODUCT_CREATED, aggregate_id: product.id)
      expect(OutboxMessage.find_by!(domain_event_id: event.id).status).to eq("pending")
    end
  end

  it "publishes product-variant-stock-adjusted when stock is adjusted" do
    variant = within_tenant(tenant) { create(:product_variant, product: create(:product, tenant: tenant)) }

    within_tenant(tenant) do
      result = CommandBus.dispatch(Catalog::Commands::AdjustVariantStock, variant: variant, stock_total: 15)

      expect(result.success).to be(true)
      event = DomainEvent.find_by!(
        event_type: OmniModa::KafkaTopics::PRODUCT_VARIANT_STOCK_ADJUSTED,
        aggregate_id: variant.id
      )
      expect(event.payload).to include("stock_total" => 15)
    end
  end

  it "publishes social-post-created when a post is created" do
    product = within_tenant(tenant) { create(:product, tenant: tenant) }

    within_tenant(tenant) do
      post = tenant.social_posts.build(product: product, media_type: "image")
      result = CommandBus.dispatch(Social::Commands::CreatePost, social_post: post)

      expect(result.success).to be(true)
      event = DomainEvent.find_by!(
        event_type: OmniModa::KafkaTopics::SOCIAL_POST_CREATED,
        aggregate_id: post.id
      )
      expect(event.payload).to include("product_id" => product.id)
    end
  end

  it "publishes social-highlight-pinned when a story highlight is pinned" do
    product = within_tenant(tenant) { create(:product, tenant: tenant) }
    post = create(:social_post, :stories, :published, tenant: tenant, product: product)

    within_tenant(tenant) do
      result = CommandBus.dispatch(Social::Commands::PinHighlight, post: post)

      expect(result.success).to be(true)
      event = DomainEvent.find_by!(
        event_type: OmniModa::KafkaTopics::SOCIAL_HIGHLIGHT_PINNED,
        aggregate_id: post.id
      )
      expect(event.payload).to include("highlight_category" => post.highlight_category)
    end
  end
end
