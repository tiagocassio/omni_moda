require "rails_helper"

RSpec.describe Social::PublishProductJob do
  let(:base_url) { "https://graph.facebook.com/v23.0" }
  let(:instagram_user_id) { "17841400000000000" }
  let(:access_token) { "job-secret-token" }
  let(:tenant) { create(:tenant, slug: "demo", instagram_user_id: instagram_user_id, instagram_access_token: access_token) }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Midi", category: "Vestidos") }

  let(:media_url) { "#{base_url}/#{instagram_user_id}/media" }
  let(:publish_url) { "#{base_url}/#{instagram_user_id}/media_publish" }
  let(:json_headers) { { "Content-Type" => "application/json" } }
  let(:auth_headers) { { "Authorization" => "Bearer #{access_token}", "Accept" => "application/json" } }

  around do |example|
    keys = %w[INSTAGRAM_GRAPH_BASE_URL INSTAGRAM_STUB STOREFRONT_BASE_URL MEDIA_BASE_URL]
    saved = keys.index_with { |key| ENV[key] }
    ENV["INSTAGRAM_GRAPH_BASE_URL"] = "https://graph.facebook.com/v23.0"
    ENV["STOREFRONT_BASE_URL"] = "https://loja.example.test"
    ENV["MEDIA_BASE_URL"] = "https://media.example.test"
    ENV.delete("INSTAGRAM_STUB")
    example.run
  ensure
    keys.each { |key| saved[key].nil? ? ENV.delete(key) : ENV[key] = saved[key] }
  end

  def form_body(hash)
    URI.encode_www_form(hash)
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

  def create_post(media_type: "image", photos: 1, caption: "Legenda pronta", **attrs)
    attach_photos(product, photos) if photos.positive?
    create(:social_post, tenant: tenant, product: product, media_type: media_type, caption: caption, **attrs)
  end

  def post_media_urls(post)
    within_tenant(post.tenant) do
      post.selected_photo_attachments.map { |attachment| Social::Urls.media_url(attachment) }
    end
  end

  def stub_media_container(body, id:)
    stub_request(:post, media_url)
      .with(headers: auth_headers, body: form_body(body))
      .to_return(status: 200, body: { id: id }.to_json, headers: json_headers)
  end

  def stub_status(container_id, status_code)
    stub_request(:get, "#{base_url}/#{container_id}?fields=status_code")
      .with(headers: auth_headers)
      .to_return(status: 200, body: { id: container_id, status_code: status_code }.to_json, headers: json_headers)
  end

  def stub_publish(container_id, media_id)
    stub_request(:post, publish_url)
      .with(headers: auth_headers, body: form_body("creation_id" => container_id))
      .to_return(status: 200, body: { id: media_id }.to_json, headers: json_headers)
  end

  def stub_permalink(media_id, url: "https://www.instagram.com/p/abc/")
    stub_request(:get, "#{base_url}/#{media_id}?fields=permalink")
      .with(headers: auth_headers)
      .to_return(status: 200, body: { id: media_id, permalink: url }.to_json, headers: json_headers)
  end

  describe "IMAGE posts" do
    it "creates the container, polls, publishes and stores media id and permalink" do
      post = create_post
      url = post_media_urls(post).first
      stub_media_container({ "image_url" => url, "caption" => "Legenda pronta" }, id: "container-1")
      stub_status("container-1", "FINISHED")
      stub_publish("container-1", "media-1")
      stub_permalink("media-1")

      described_class.perform_now(post.id, tenant.id)

      within_tenant(tenant) do
        post.reload
        expect(post).to be_published
        expect(post.instagram_container_id).to eq("container-1")
        expect(post.instagram_media_id).to eq("media-1")
        expect(post.permalink).to eq("https://www.instagram.com/p/abc/")
        expect(post.published_at).to be_present
        expect(post.error_message).to be_nil
      end

      expect(WebMock).to have_requested(:post, media_url).once
      expect(WebMock).to have_requested(:get, "#{base_url}/container-1?fields=status_code").once
      expect(WebMock).to have_requested(:post, publish_url).once
      expect(WebMock).to have_requested(:get, "#{base_url}/media-1?fields=permalink").once
    end

    it "builds the caption from the product when the post has none" do
      create(:product_variant, product: product, sku: "VEST-P", size: "P",
                               price_cents: 15_990, stock_total: 2)
      post = create_post(caption: nil)
      url = post_media_urls(post).first
      expected_caption = within_tenant(tenant) do
        Social::CaptionBuilder.call(product: product.reload, tenant: tenant)
      end

      expect(expected_caption).to include("Vestido Midi", "R$ 159,90", "Tamanhos disponíveis: P",
                                         "https://loja.example.test/s/demo")

      stub_media_container({ "image_url" => url, "caption" => expected_caption }, id: "container-caption")
      stub_status("container-caption", "FINISHED")
      stub_publish("container-caption", "media-caption")
      stub_permalink("media-caption")

      described_class.perform_now(post.id, tenant.id)

      expect(within_tenant(tenant) { post.reload }).to be_published
    end

    it "publishes in stub mode when the tenant has no Instagram credentials" do
      stub_tenant = create(:tenant, slug: "stub-store")
      stub_product = create(:product, tenant: stub_tenant, category: "Vestidos")
      post = create(:social_post, tenant: stub_tenant, product: stub_product, media_type: "stories", caption: nil)

      described_class.perform_now(post.id, stub_tenant.id)

      within_tenant(stub_tenant) do
        post.reload
        expect(post).to be_published
        expect(post.instagram_container_id).to start_with("stub_container_")
        expect(post.instagram_media_id).to start_with("stub_media_")
        expect(post.permalink).to start_with("https://www.instagram.com/p/stub_media_")
        expect(post.published_at).to be_present
        expect(post.highlight_category).to eq("Vestidos")
      end
      expect(WebMock).not_to have_requested(:any, /graph\.facebook\.com/)
    end
  end

  describe "CAROUSEL posts" do
    it "creates child containers for each photo and then the carousel container" do
      post = create_post(media_type: "carousel", photos: 2)
      first_url, second_url = post_media_urls(post)

      stub_media_container({ "image_url" => first_url, "is_carousel_item" => "true" }, id: "child-1")
      stub_media_container({ "image_url" => second_url, "is_carousel_item" => "true" }, id: "child-2")
      stub_media_container(
        { "media_type" => "CAROUSEL", "children" => "child-1,child-2", "caption" => "Legenda pronta" },
        id: "container-carousel"
      )
      stub_status("container-carousel", "FINISHED")
      stub_publish("container-carousel", "media-carousel")
      stub_permalink("media-carousel")

      described_class.perform_now(post.id, tenant.id)

      within_tenant(tenant) do
        post.reload
        expect(post).to be_published
        expect(post.instagram_container_id).to eq("container-carousel")
        expect(post.instagram_media_id).to eq("media-carousel")
      end

      expect(WebMock).to have_requested(:post, media_url)
        .with(body: form_body("media_type" => "CAROUSEL", "children" => "child-1,child-2", "caption" => "Legenda pronta"))
        .once
      expect(WebMock).to have_requested(:post, media_url).with(body: form_body("image_url" => first_url, "is_carousel_item" => "true")).once
      expect(WebMock).to have_requested(:post, media_url).with(body: form_body("image_url" => second_url, "is_carousel_item" => "true")).once
    end

    it "fails a carousel with fewer than two photos" do
      post = create_post(media_type: "carousel", photos: 1)

      described_class.perform_now(post.id, tenant.id)

      within_tenant(tenant) do
        post.reload
        expect(post).to be_failed
        expect(post.error_message).to eq("Um carrossel precisa de pelo menos 2 fotos.")
      end
      expect(WebMock).not_to have_requested(:any, /graph\.facebook\.com/)
    end
  end

  describe "STORIES posts" do
    it "publishes the story without caption and records the highlight category" do
      post = create_post(media_type: "stories", caption: "não enviada")
      url = post_media_urls(post).first
      stub_media_container({ "media_type" => "STORIES", "image_url" => url }, id: "container-story")
      stub_status("container-story", "FINISHED")
      stub_publish("container-story", "media-story")
      stub_permalink("media-story")

      described_class.perform_now(post.id, tenant.id)

      within_tenant(tenant) do
        post.reload
        expect(post).to be_published
        expect(post.media_type).to eq("stories")
        expect(post.highlight_category).to eq("Vestidos")
        expect(post.highlight_pinned_at).to be_nil
      end
      expect(WebMock).not_to have_requested(:post, media_url).with(body: /caption/)
    end
  end

  describe "REELS posts" do
    it "fails reels without a video url in real mode" do
      post = create_post(media_type: "reels", photos: 1)

      described_class.perform_now(post.id, tenant.id)

      within_tenant(tenant) do
        post.reload
        expect(post).to be_failed
        expect(post.error_message).to eq("Reels precisa de um vídeo configurado.")
      end
    end
  end

  describe "polling IN_PROGRESS containers" do
    it "re-enqueues itself with a backoff when the container is still processing" do
      post = create_post
      url = post_media_urls(post).first
      stub_media_container({ "image_url" => url, "caption" => "Legenda pronta" }, id: "container-1")
      stub_status("container-1", "IN_PROGRESS")

      freeze_time do
        expect do
          described_class.perform_now(post.id, tenant.id)
        end.to have_enqueued_job(described_class).with(post.id, tenant.id, 1)

        expect(enqueued_jobs.last[:at].to_f).to be_within(1).of(10.seconds.from_now.to_f)
      end

      within_tenant(tenant) do
        post.reload
        expect(post).to be_processing
        expect(post.instagram_container_id).to eq("container-1")
        expect(post.published_at).to be_nil
        expect(post.error_message).to be_nil
      end
    end

    it "polls the existing container without creating a new one and publishes when FINISHED" do
      post = create_post
      within_tenant(tenant) { post.update!(status: :processing, instagram_container_id: "container-1") }
      stub_status("container-1", "FINISHED")
      stub_publish("container-1", "media-1")
      stub_permalink("media-1")

      described_class.perform_now(post.id, tenant.id, 1)

      within_tenant(tenant) do
        post.reload
        expect(post).to be_published
        expect(post.instagram_media_id).to eq("media-1")
      end
      expect(WebMock).not_to have_requested(:post, media_url)
      expect(WebMock).to have_requested(:post, publish_url).once
    end

    it "fails after exhausting the poll attempts" do
      post = create_post
      within_tenant(tenant) { post.update!(status: :processing, instagram_container_id: "container-1") }
      stub_status("container-1", "IN_PROGRESS")

      expect do
        described_class.perform_now(post.id, tenant.id, described_class::MAX_POLL_ATTEMPTS)
      end.not_to have_enqueued_job(described_class)

      within_tenant(tenant) do
        post.reload
        expect(post).to be_failed
        expect(post.error_message).to include("Tempo esgotado")
      end
    end
  end

  describe "failure handling" do
    it "marks the post failed when the API rejects the container" do
      post = create_post
      url = post_media_urls(post).first
      stub_request(:post, media_url)
        .with(headers: auth_headers, body: form_body("image_url" => url, "caption" => "Legenda pronta"))
        .to_return(status: 400, headers: json_headers,
                   body: { error: { message: "Invalid image", code: 100 } }.to_json)

      described_class.perform_now(post.id, tenant.id)

      within_tenant(tenant) do
        post.reload
        expect(post).to be_failed
        expect(post.error_message).to include("Invalid image", "400")
        expect(post.published_at).to be_nil
        expect(post.instagram_media_id).to be_nil
      end
      expect(WebMock).not_to have_requested(:post, publish_url)
    end

    it "redacts the access token from stored error messages" do
      post = create_post
      url = post_media_urls(post).first
      stub_request(:post, media_url)
        .with(headers: auth_headers, body: form_body("image_url" => url, "caption" => "Legenda pronta"))
        .to_return(status: 400, headers: json_headers,
                   body: { error: { message: "Bad token #{access_token}", code: 100 } }.to_json)

      described_class.perform_now(post.id, tenant.id)

      message = within_tenant(tenant) { post.reload.error_message }
      expect(message).not_to include(access_token)
      expect(message).to include("[REDACTED]")
    end

    it "marks the post failed when the container status is ERROR" do
      post = create_post
      within_tenant(tenant) { post.update!(status: :processing, instagram_container_id: "container-1") }
      stub_status("container-1", "ERROR")

      described_class.perform_now(post.id, tenant.id)

      within_tenant(tenant) do
        post.reload
        expect(post).to be_failed
        expect(post.error_message).to eq("O Instagram rejeitou a mídia enviada.")
      end
    end

    it "marks the post failed when the container status is EXPIRED" do
      post = create_post
      within_tenant(tenant) { post.update!(status: :processing, instagram_container_id: "container-1") }
      stub_status("container-1", "EXPIRED")

      described_class.perform_now(post.id, tenant.id)

      within_tenant(tenant) do
        post.reload
        expect(post).to be_failed
        expect(post.error_message).to eq("O contêiner de mídia expirou antes da publicação.")
      end
    end

    it "fails without photos for image posts in real mode" do
      post = create_post(photos: 0)

      described_class.perform_now(post.id, tenant.id)

      within_tenant(tenant) do
        post.reload
        expect(post).to be_failed
        expect(post.error_message).to eq("Nenhuma foto selecionada para publicação.")
      end
      expect(WebMock).not_to have_requested(:any, /graph\.facebook\.com/)
    end

    it "fails with a clear message when credentials are missing in real mode" do
      ENV["INSTAGRAM_STUB"] = "false"
      bare_tenant = create(:tenant, slug: "no-credentials")
      bare_product = create(:product, tenant: bare_tenant, category: "Vestidos")
      attach_photos(bare_product, 1)
      post = create(:social_post, tenant: bare_tenant, product: bare_product, caption: "Legenda")

      described_class.perform_now(post.id, bare_tenant.id)

      within_tenant(bare_tenant) do
        post.reload
        expect(post).to be_failed
        expect(post.error_message).to eq("Credenciais do Instagram não configuradas para esta loja.")
      end
      expect(WebMock).not_to have_requested(:any, /graph\.facebook\.com/)
    end

    it "marks the post failed once rate limit retries are exhausted" do
      post = create_post
      error = Social::InstagramClient::RateLimitError.new("Too many calls", status: 429, code: 4)

      described_class.new.fail_permanently(post.id, tenant.id, error)

      within_tenant(tenant) do
        post.reload
        expect(post).to be_failed
        expect(post.error_message).to include("Too many calls")
      end
    end
  end

  describe "rate limit retries" do
    it "re-enqueues the job with backoff on RateLimitError" do
      post = create_post
      stub_request(:post, media_url)
        .to_return(status: 429, headers: json_headers,
                   body: { error: { message: "Too many calls", code: 4 } }.to_json)

      expect do
        described_class.perform_now(post.id, tenant.id)
      end.to have_enqueued_job(described_class).with(post.id, tenant.id)

      within_tenant(tenant) do
        post.reload
        expect(post).not_to be_failed
      end
    end
  end

  describe "guards" do
    it "does nothing when the post belongs to another tenant" do
      post = create_post
      other_tenant = create(:tenant, slug: "other-store")

      described_class.perform_now(post.id, other_tenant.id)

      expect(within_tenant(tenant) { post.reload }).to be_draft
      expect(WebMock).not_to have_requested(:any, /graph\.facebook\.com/)
    end

    it "returns silently when the tenant no longer exists" do
      post = create_post

      expect { described_class.perform_now(post.id, 0) }.not_to raise_error
    end

    it "skips posts that were already published" do
      post = create_post
      within_tenant(tenant) do
        post.update!(status: :published, instagram_media_id: "ig-done", published_at: Time.current)
      end

      described_class.perform_now(post.id, tenant.id)

      expect(WebMock).not_to have_requested(:any, /graph\.facebook\.com/)
      expect(within_tenant(tenant) { post.reload.instagram_media_id }).to eq("ig-done")
    end
  end
end
