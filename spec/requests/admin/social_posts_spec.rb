require "rails_helper"

RSpec.describe "Admin social posts", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", name: "Loja Demo") }
  let(:owner) { create(:user, email: "owner@example.com", password: "password123", name: "Owner") }
  let(:staff) { create(:user, email: "staff@example.com", password: "password123", name: "Staff") }
  let(:outsider) { create(:user, email: "outsider@example.com", password: "password123", name: "Outsider") }
  let!(:product) { create(:product, tenant: tenant, name: "Vestido Midi", category: "Vestidos") }
  let!(:variant) do
    create(:product_variant, product: product, sku: "VEST-001", size: "M", price_cents: 15_990, stock_total: 3)
  end

  before do
    host! "demo.example.com"
    clear_enqueued_jobs
    create_membership(tenant: tenant, user: owner, role: "owner")
    create_membership(tenant: tenant, user: staff, role: "staff")
    create_membership(tenant: create(:tenant, slug: "other"), user: outsider, role: "owner")
  end

  def sign_in(user, password: "password123")
    post session_path, params: { email: user.email, password: password }
  end

  def attach_photos(target, count)
    within_tenant(target.tenant) do
      count.times do |index|
        target.photos.attach(
          io: File.open(Rails.root.join("spec/fixtures/files/sample.png")),
          filename: "sample-#{index}.png",
          content_type: "image/png"
        )
      end
    end
  end

  def form_element
    Nokogiri::HTML(response.body)
  end

  describe "GET /admin/social_posts" do
    it "redirects guests to the login page" do
      get admin_social_posts_path

      expect(response).to redirect_to(login_path)
    end

    it "lists posts with status badges, permalinks and the pending highlights checklist" do
      published = create(:social_post, :published, tenant: tenant, product: product,
                          permalink: "https://www.instagram.com/p/abc/")
      failed = create(:social_post, :failed, tenant: tenant, product: product, error_message: "Invalid image")
      pending_story = create(:social_post, :stories, :published, tenant: tenant, product: product)
      pinned_story = create(:social_post, :stories, :published, tenant: tenant, product: product,
                              highlight_pinned_at: 1.hour.ago)
      sign_in(owner)

      get admin_social_posts_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Publicações no Instagram")
      expect(response.body).to include("Publicado")
      expect(response.body).to include("Falhou")
      expect(response.body).to include("Ver no Instagram")
      expect(response.body).to include("https://www.instagram.com/p/abc/")
      expect(response.body).to include("Invalid image")
      expect(response.body).to include(retry_publish_admin_social_post_path(failed))
      expect(response.body).to include("Destaques pendentes (Stories)")
      expect(response.body).to include("Story publicado! Toque para fixar no Destaque Vestidos")

      html = form_element
      expect(html.at_css("#pending_highlight_social_post_#{pending_story.id}")).to be_present
      expect(html.at_css("#pending_highlight_social_post_#{pinned_story.id}")).to be_nil
      expect(html.at_css("#social_post_#{published.id}")).to be_present
    end

    it "shows empty states when there are no posts or pending highlights" do
      sign_in(owner)

      get admin_social_posts_path

      expect(response.body).to include("Nenhuma publicação ainda.")
      expect(response.body).to include("Nenhum Story pendente de destaque.")
    end

    it "allows staff to access the page" do
      sign_in(staff)

      get admin_social_posts_path

      expect(response).to have_http_status(:ok)
    end

    it "allows a platform super admin without a membership" do
      admin = create(:user, :admin, email: "admin@example.com", password: "password123")
      sign_in(admin)

      get admin_social_posts_path

      expect(response).to have_http_status(:ok)
    end

    it "denies a user who belongs to another store" do
      sign_in(owner)
      host! "other.example.com"

      get admin_social_posts_path

      expect(response).to redirect_to(login_path)
    end
  end

  describe "GET /admin/products/:id (publish form)" do
    it "shows the publish modal with prefilled caption, media types and photo selection" do
      attach_photos(product, 2)
      ids = within_tenant(tenant) { product.photos.attachments.map(&:id).sort }
      sign_in(owner)

      get admin_product_path(product)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Publicar no Instagram")
      expect(response.body).to include('data-controller="modal"')
      expect(response.body).to include('data-action="modal#open"')
      expect(response.body).to include("action=\"#{admin_social_posts_path}\"")
      expect(response.body).to include("Vestido Midi")
      expect(response.body).to include("Preço: R$ 159,90")
      expect(response.body).to include("Tamanhos disponíveis: M")
      expect(response.body).to include("http://localhost:3001/s/demo")

      html = form_element
      options = html.css("select[name='social_post[media_type]'] option").map(&:text).map(&:strip)
      expect(options).to eq([ "Feed", "Carrossel", "Reels", "Story" ])

      checkbox_values = html.css("input[name='social_post[photo_attachment_ids][]'][type='checkbox']").map { |input| input["value"].to_s }
      expect(checkbox_values).to match_array(ids)
    end

    it "explains the stub mode when the product has no photos yet" do
      sign_in(owner)

      get admin_product_path(product)

      expect(response.body).to include("modo de teste (stub)")
    end
  end

  describe "POST /admin/social_posts" do
    before { attach_photos(product, 2) }

    it "creates a story post, stores the highlight category and enqueues the publish job" do
      photo_ids = within_tenant(tenant) { product.photos.attachments.map(&:id).sort }
      sign_in(owner)

      expect do
        post admin_social_posts_path, params: {
          social_post: {
            product_id: product.id,
            media_type: "stories",
            caption: "Story da semana",
            photo_attachment_ids: [ "", photo_ids.last.to_s ]
          }
        }
      end.to change { within_tenant(tenant) { SocialPost.count } }.by(1)
        .and have_enqueued_job(Social::PublishProductJob)

      expect(response).to redirect_to(admin_social_posts_path)
      expect(flash[:notice]).to eq("Publicação enfileirada para o Instagram.")

      created = within_tenant(tenant) { SocialPost.order(:id).last }
      expect(created.product_id).to eq(product.id)
      expect(created.media_type).to eq("stories")
      expect(created.status).to eq("draft")
      expect(created.caption).to eq("Story da semana")
      expect(created.highlight_category).to eq("Vestidos")
      expect(created.photo_attachment_ids).to eq([ photo_ids.last ])
      expect(Social::PublishProductJob).to have_been_enqueued.with(created.id, tenant.id)
    end

    it "allows staff to create a post and defaults the caption when blank" do
      sign_in(staff)

      expect do
        post admin_social_posts_path, params: {
          social_post: { product_id: product.id, media_type: "image", caption: "  ", photo_attachment_ids: [ "" ] }
        }
      end.to change { within_tenant(tenant) { SocialPost.count } }.by(1)
        .and have_enqueued_job(Social::PublishProductJob)

      created = within_tenant(tenant) { SocialPost.order(:id).last }
      expect(created.media_type).to eq("image")
      expect(created.caption).to be_nil
      expect(created.photo_attachment_ids).to eq([])
    end

    it "ignores photo attachment ids that do not belong to the product" do
      other_product = create(:product, tenant: tenant, name: "Outro Produto")
      attach_photos(other_product, 1)
      foreign_id = within_tenant(tenant) { other_product.photos.attachments.first.id }
      own_id = within_tenant(tenant) { product.photos.attachments.first.id }
      sign_in(owner)

      post admin_social_posts_path, params: {
        social_post: {
          product_id: product.id, media_type: "image", caption: "Legenda",
          photo_attachment_ids: [ foreign_id.to_s, own_id.to_s ]
        }
      }

      created = within_tenant(tenant) { SocialPost.order(:id).last }
      expect(created.photo_attachment_ids).to eq([ own_id ])
    end

    it "returns 404 for a product from another tenant" do
      other_product = create(:product, tenant: create(:tenant, slug: "another"))
      sign_in(owner)

      expect do
        post admin_social_posts_path, params: { social_post: { product_id: other_product.id, media_type: "image" } }
      end.not_to change { within_tenant(tenant) { SocialPost.count } }

      expect(response).to have_http_status(:not_found)
      expect(Social::PublishProductJob).not_to have_been_enqueued
    end

    it "redirects back with an alert when the post is invalid" do
      sign_in(owner)

      expect do
        post admin_social_posts_path, params: {
          social_post: { product_id: product.id, media_type: "video" }
        }
      end.not_to change { within_tenant(tenant) { SocialPost.count } }

      expect(response).to redirect_to(admin_product_path(product))
      expect(flash[:alert]).to be_present
      expect(Social::PublishProductJob).not_to have_been_enqueued
    end

    it "redirects guests to the login page" do
      expect do
        post admin_social_posts_path, params: { social_post: { product_id: product.id, media_type: "image" } }
      end.not_to change { within_tenant(tenant) { SocialPost.count } }

      expect(response).to redirect_to(login_path)
    end

    it "denies a user who belongs to another store" do
      sign_in(owner)
      host! "other.example.com"

      expect do
        post admin_social_posts_path, params: { social_post: { product_id: product.id, media_type: "image" } }
      end.not_to change { within_tenant(tenant) { SocialPost.count } }

      expect(response).to redirect_to(login_path)
    end
  end

  describe "PATCH /admin/social_posts/:id/pin_highlight" do
    let!(:story) { create(:social_post, :stories, :published, tenant: tenant, product: product) }

    it "marks a published story as pinned for the owner" do
      sign_in(owner)

      patch pin_highlight_admin_social_post_path(story)

      expect(response).to redirect_to(admin_social_posts_path)
      expect(flash[:notice]).to eq("Story fixado no Destaque Vestidos.")
      expect(within_tenant(tenant) { story.reload.highlight_pinned_at }).to be_present

      get admin_social_posts_path
      expect(form_element.at_css("#pending_highlight_social_post_#{story.id}")).to be_nil
    end

    it "updates the pending highlights and the post row with a Turbo Stream response" do
      sign_in(owner)

      patch pin_highlight_admin_social_post_path(story),
            headers: { "Accept" => "text/vnd.turbo-stream.html" }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include("turbo-stream")
      expect(response.body).to include('target="pending_highlights"')
      expect(response.body).to include("Nenhum Story pendente de destaque.")
      expect(response.body).to include('target="social_post_' + story.id.to_s + '"')
      expect(response.body).to include("Fixado no Destaque")
      expect(within_tenant(tenant) { story.reload.highlight_pinned_at }).to be_present
    end

    it "allows staff to pin a story" do
      sign_in(staff)

      patch pin_highlight_admin_social_post_path(story)

      expect(response).to redirect_to(admin_social_posts_path)
      expect(within_tenant(tenant) { story.reload.highlight_pinned_at }).to be_present
    end

    it "rejects non-story posts" do
      image_post = create(:social_post, :published, tenant: tenant, product: product)
      sign_in(owner)

      patch pin_highlight_admin_social_post_path(image_post)

      expect(response).to redirect_to(admin_social_posts_path)
      expect(flash[:alert]).to eq("Somente Stories podem ser fixados em Destaques.")
      expect(within_tenant(tenant) { image_post.reload.highlight_pinned_at }).to be_nil
    end

    it "returns 404 for a story from another tenant" do
      other_story = create(:social_post, :stories, :published, tenant: create(:tenant, slug: "third"))
      sign_in(owner)

      patch pin_highlight_admin_social_post_path(other_story)

      expect(response).to have_http_status(:not_found)
    end

    it "redirects guests to the login page" do
      patch pin_highlight_admin_social_post_path(story)

      expect(response).to redirect_to(login_path)
    end
  end

  describe "POST /admin/social_posts/:id/retry_publish" do
    let!(:failed_post) do
      create(:social_post, :failed, tenant: tenant, product: product, instagram_container_id: "old-container")
    end

    it "resets the failed post and re-enqueues the publish job" do
      sign_in(owner)

      expect do
        post retry_publish_admin_social_post_path(failed_post)
      end.to have_enqueued_job(Social::PublishProductJob).with(failed_post.id, tenant.id)

      expect(response).to redirect_to(admin_social_posts_path)
      expect(flash[:notice]).to eq("Publicação reenviada para a fila.")

      within_tenant(tenant) do
        failed_post.reload
        expect(failed_post).to be_draft
        expect(failed_post.error_message).to be_nil
        expect(failed_post.instagram_container_id).to be_nil
      end
    end

    it "allows staff to retry a failed post" do
      sign_in(staff)

      expect do
        post retry_publish_admin_social_post_path(failed_post)
      end.to have_enqueued_job(Social::PublishProductJob)

      expect(response).to redirect_to(admin_social_posts_path)
    end

    it "refuses to retry a post that is not failed" do
      published = create(:social_post, :published, tenant: tenant, product: product)
      sign_in(owner)

      expect do
        post retry_publish_admin_social_post_path(published)
      end.not_to have_enqueued_job(Social::PublishProductJob)

      expect(response).to redirect_to(admin_social_posts_path)
      expect(flash[:alert]).to eq("Somente publicações com falha podem ser reenviadas.")
      expect(within_tenant(tenant) { published.reload }).to be_published
    end

    it "returns 404 for a post from another tenant" do
      other_post = create(:social_post, :failed, tenant: create(:tenant, slug: "fourth"))
      sign_in(owner)

      post retry_publish_admin_social_post_path(other_post)

      expect(response).to have_http_status(:not_found)
    end

    it "redirects guests to the login page" do
      post retry_publish_admin_social_post_path(failed_post)

      expect(response).to redirect_to(login_path)
    end
  end
end
