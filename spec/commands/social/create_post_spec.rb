require "rails_helper"

RSpec.describe Social::Commands::CreatePost do
  let(:tenant) { create(:tenant, slug: "demo") }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Midi", category: "Vestidos") }

  before { clear_enqueued_jobs }

  def attach_photo(target)
    within_tenant(target.tenant) do
      target.photos.attach(
        io: File.open(Rails.root.join("spec/fixtures/files/sample.png")),
        filename: "sample.png",
        content_type: "image/png"
      )
      target.photos.attachments.first.id
    end
  end

  it "creates a post, keeps only the product photos and enqueues the publish job" do
    own_photo_id = attach_photo(product)
    other_product = create(:product, tenant: tenant, name: "Saia")
    foreign_photo_id = attach_photo(other_product)

    post = within_tenant(tenant) do
      tenant.social_posts.build(
        product: product,
        media_type: "stories",
        caption: "Story da semana",
        photo_attachment_ids: [ own_photo_id, foreign_photo_id ]
      )
    end

    result = within_tenant(tenant) do
      CommandBus.dispatch(described_class, social_post: post)
    end

    expect(result.success).to be(true)
    expect(result.social_post).to be_persisted
    expect(result.social_post.photo_attachment_ids).to eq([ own_photo_id ])

    within_tenant(tenant) do
      saved = SocialPost.find(result.social_post.id)
      expect(saved.media_type).to eq("stories")
      expect(saved.status).to eq("draft")
      expect(saved.highlight_category).to eq("Vestidos")
    end
    expect(Social::PublishProductJob).to have_been_enqueued.with(result.social_post.id, tenant.id)
  end

  it "returns validation errors and does not enqueue a job when invalid" do
    post = within_tenant(tenant) do
      tenant.social_posts.build(product: product, media_type: "video")
    end

    result = within_tenant(tenant) do
      described_class.call(social_post: post)
    end

    expect(result.success).to be(false)
    expect(result.social_post.errors[:media_type]).to be_present
    expect(Social::PublishProductJob).not_to have_been_enqueued
  end
end
