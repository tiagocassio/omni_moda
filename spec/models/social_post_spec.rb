require "rails_helper"

RSpec.describe SocialPost do
  let(:tenant) { create(:tenant) }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Midi", category: "Vestidos") }

  def attach_photos(target, count)
    count.times do |index|
      target.photos.attach(
        io: File.open(Rails.root.join("spec/fixtures/files/sample.png")),
        filename: "sample-#{index}.png",
        content_type: "image/png"
      )
    end
  end

  it "defaults to image media type, draft status and an empty photo selection" do
    post = within_tenant(tenant) { SocialPost.create!(tenant: tenant, product: product) }

    expect(post.media_type).to eq("image")
    expect(post.status).to eq("draft")
    expect(post.photo_attachment_ids).to eq([])
    expect(post.instagram_media_id).to be_nil
  end

  it "rejects unknown media types and statuses" do
    invalid_type = build(:social_post, tenant: tenant, product: product, media_type: "video")
    invalid_status = build(:social_post, tenant: tenant, product: product, status: "archived")

    within_tenant(tenant) do
      expect(invalid_type).not_to be_valid
      expect(invalid_type.errors[:media_type]).to be_present
      expect(invalid_status).not_to be_valid
      expect(invalid_status.errors[:status]).to be_present
    end
  end

  it "registers media type and status check constraints in the database" do
    names = ActiveRecord::Base.connection.check_constraints(:social_posts).map(&:name)

    expect(names).to include("social_posts_media_type_valid", "social_posts_status_valid")
  end

  it "enforces the media type check constraint in the database" do
    post = within_tenant(tenant) { create(:social_post, tenant: tenant, product: product) }

    expect do
      within_tenant(tenant) { post.update_column(:media_type, "video") }
    end.to raise_error(ActiveRecord::StatementInvalid, /check constraint/i)
  end

  it "rejects a product from another tenant" do
    other_product = create(:product, tenant: create(:tenant))
    post = build(:social_post, tenant: tenant, product: other_product)

    within_tenant(tenant) do
      expect(post).not_to be_valid
      expect(post.errors[:product]).to be_present
    end
  end

  it "enforces unique instagram_media_id inside the tenant" do
    within_tenant(tenant) do
      create(:social_post, :published, tenant: tenant, product: product, instagram_media_id: "ig-1")
      duplicate = build(:social_post, tenant: tenant, product: product, instagram_media_id: "ig-1")

      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:instagram_media_id]).to be_present
    end
  end

  it "allows several posts without an instagram_media_id" do
    within_tenant(tenant) do
      create(:social_post, tenant: tenant, product: product, instagram_media_id: nil)
      expect { create(:social_post, tenant: tenant, product: product, instagram_media_id: nil) }.not_to raise_error
    end
  end

  it "normalizes blank instagram_media_id to nil" do
    post = build(:social_post, tenant: tenant, product: product, instagram_media_id: "  ")

    expect(post.instagram_media_id).to be_nil
  end

  it "defaults highlight_category to the product category for stories" do
    post = within_tenant(tenant) { create(:social_post, :stories, tenant: tenant, product: product) }

    expect(post.highlight_category).to eq("Vestidos")
  end

  it "falls back to the default highlight category when the product has none" do
    uncategorized = create(:product, tenant: tenant, category: nil)
    post = within_tenant(tenant) { create(:social_post, :stories, tenant: tenant, product: uncategorized) }

    expect(post.highlight_category).to eq("Destaques")
  end

  it "keeps an explicit highlight_category on stories" do
    post = within_tenant(tenant) do
      create(:social_post, :stories, tenant: tenant, product: product, highlight_category: "Novidades")
    end

    expect(post.highlight_category).to eq("Novidades")
  end

  it "does not set highlight_category for non-story posts" do
    post = within_tenant(tenant) { create(:social_post, tenant: tenant, product: product) }

    expect(post.highlight_category).to be_nil
  end

  it "returns published, unpinned stories as pending highlights" do
    pending_story = within_tenant(tenant) { create(:social_post, :stories, :published, tenant: tenant, product: product) }

    within_tenant(tenant) do
      create(:social_post, :stories, :published, tenant: tenant, product: product, highlight_pinned_at: Time.current)
      create(:social_post, :stories, tenant: tenant, product: product)
      create(:social_post, :published, tenant: tenant, product: product)

      expect(SocialPost.pending_highlights).to eq([ pending_story ])
    end
  end

  it "uses every product photo when no photo selection is stored" do
    within_tenant(tenant) do
      attach_photos(product, 2)
      post = create(:social_post, tenant: tenant, product: product)

      expect(post.selected_photo_attachments.map(&:id)).to eq(product.photos.attachments.map(&:id).sort)
    end
  end

  it "uses only the selected photo attachment ids" do
    within_tenant(tenant) do
      attach_photos(product, 2)
      ids = product.photos.attachments.map(&:id).sort
      post = create(:social_post, tenant: tenant, product: product, photo_attachment_ids: [ "", ids.last.to_s ])

      expect(post.photo_attachment_ids).to eq([ ids.last ])
      expect(post.selected_photo_attachments.map(&:id)).to eq([ ids.last ])
    end
  end
end
