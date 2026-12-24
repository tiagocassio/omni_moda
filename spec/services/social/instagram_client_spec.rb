require "rails_helper"

RSpec.describe Social::InstagramClient do
  let(:base_url) { "https://graph.facebook.com/v23.0" }
  let(:instagram_user_id) { "17841400000000000" }
  let(:access_token) { "secret-token" }
  let(:client) { described_class.new(instagram_user_id: instagram_user_id, access_token: access_token) }
  let(:auth_headers) { { "Authorization" => "Bearer #{access_token}", "Accept" => "application/json" } }
  let(:json_headers) { { "Content-Type" => "application/json" } }
  let(:media_url) { "#{base_url}/#{instagram_user_id}/media" }

  around do |example|
    keys = %w[INSTAGRAM_GRAPH_BASE_URL INSTAGRAM_STUB]
    saved = keys.index_with { |key| ENV[key] }
    keys.each { |key| ENV.delete(key) }
    example.run
  ensure
    keys.each { |key| saved[key].nil? ? ENV.delete(key) : ENV[key] = saved[key] }
  end

  def form_body(hash)
    URI.encode_www_form(hash)
  end

  describe "#create_container" do
    it "creates an image container and returns its id" do
      body = form_body("image_url" => "https://cdn.test/vestido.jpg", "caption" => "Legenda")
      stub_request(:post, media_url)
        .with(headers: auth_headers, body: body)
        .to_return(status: 200, body: { id: "container-1" }.to_json, headers: json_headers)

      container = client.create_container(media_type: :image, image_url: "https://cdn.test/vestido.jpg", caption: "Legenda")

      expect(container).to eq("container-1")
    end

    it "creates carousel item containers flagged with is_carousel_item" do
      body = form_body("image_url" => "https://cdn.test/a.jpg", "is_carousel_item" => "true")
      stub_request(:post, media_url)
        .with(headers: auth_headers, body: body)
        .to_return(status: 200, body: { id: "child-1" }.to_json, headers: json_headers)

      item = client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg",
                                     caption: "ignored", is_carousel_item: true)

      expect(item).to eq("child-1")
    end

    it "creates a carousel parent container from children ids" do
      body = form_body("media_type" => "CAROUSEL", "children" => "child-1,child-2", "caption" => "Carrossel")
      stub_request(:post, media_url)
        .with(headers: auth_headers, body: body)
        .to_return(status: 200, body: { id: "container-carousel" }.to_json, headers: json_headers)

      container = client.create_container(media_type: :carousel, children: %w[child-1 child-2], caption: "Carrossel")

      expect(container).to eq("container-carousel")
    end

    it "creates a reels container with video_url, caption and share_to_feed" do
      body = form_body("media_type" => "REELS", "video_url" => "https://cdn.test/reel.mp4",
                       "share_to_feed" => "false", "caption" => "Reel")
      stub_request(:post, media_url)
        .with(headers: auth_headers, body: body)
        .to_return(status: 200, body: { id: "container-reel" }.to_json, headers: json_headers)

      container = client.create_container(media_type: :reels, video_url: "https://cdn.test/reel.mp4",
                                          caption: "Reel", share_to_feed: false)

      expect(container).to eq("container-reel")
    end

    it "creates a stories container with image_url and never sends a caption" do
      body = form_body("media_type" => "STORIES", "image_url" => "https://cdn.test/story.jpg")
      stub_request(:post, media_url)
        .with(headers: auth_headers, body: body)
        .to_return(status: 200, body: { id: "container-story" }.to_json, headers: json_headers)

      container = client.create_container(media_type: :stories, image_url: "https://cdn.test/story.jpg",
                                          caption: "não enviada")

      expect(container).to eq("container-story")
    end

    it "creates a stories container from video_url when provided" do
      body = form_body("media_type" => "STORIES", "video_url" => "https://cdn.test/story.mp4")
      stub_request(:post, media_url)
        .with(headers: auth_headers, body: body)
        .to_return(status: 200, body: { id: "container-story-video" }.to_json, headers: json_headers)

      container = client.create_container(media_type: :stories, image_url: "https://cdn.test/ignored.jpg",
                                          video_url: "https://cdn.test/story.mp4")

      expect(container).to eq("container-story-video")
    end

    it "raises ArgumentError for incomplete or unsupported media" do
      expect { client.create_container(media_type: :image) }.to raise_error(ArgumentError, /image_url/)
      expect { client.create_container(media_type: :carousel, children: []) }.to raise_error(ArgumentError, /children/)
      expect { client.create_container(media_type: :reels) }.to raise_error(ArgumentError, /video_url/)
      expect { client.create_container(media_type: :stories) }.to raise_error(ArgumentError, /image_url or video_url/)
      expect { client.create_container(media_type: :video, image_url: "https://cdn.test/a.jpg") }
        .to raise_error(ArgumentError, /unsupported media_type/)
    end

    it "uses INSTAGRAM_GRAPH_BASE_URL from the environment" do
      ENV["INSTAGRAM_GRAPH_BASE_URL"] = "https://graph.example.test/v99.0"
      stub_request(:post, "https://graph.example.test/v99.0/#{instagram_user_id}/media")
        .with(headers: auth_headers, body: form_body("image_url" => "https://cdn.test/a.jpg"))
        .to_return(status: 200, body: { id: "container-env" }.to_json, headers: json_headers)

      env_client = described_class.new(instagram_user_id: instagram_user_id, access_token: access_token)

      expect(env_client.base_url).to eq("https://graph.example.test/v99.0")
      expect(env_client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg")).to eq("container-env")
    end

    it "raises when the API response has no container id" do
      stub_request(:post, media_url).to_return(status: 200, body: {}.to_json, headers: json_headers)

      expect { client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg") }
        .to raise_error(described_class::ApiError, /container id/)
    end
  end

  describe "#container_status" do
    it "returns the container status_code" do
      stub_request(:get, "#{base_url}/container-1?fields=status_code")
        .with(headers: auth_headers)
        .to_return(status: 200, body: { id: "container-1", status_code: "IN_PROGRESS" }.to_json, headers: json_headers)

      expect(client.container_status(container_id: "container-1")).to eq("IN_PROGRESS")
    end

    it "raises when status_code is missing" do
      stub_request(:get, "#{base_url}/container-1?fields=status_code")
        .to_return(status: 200, body: { id: "container-1" }.to_json, headers: json_headers)

      expect { client.container_status(container_id: "container-1") }
        .to raise_error(described_class::ApiError, /status_code/)
    end
  end

  describe "#publish_container" do
    it "publishes a container and returns the Instagram media id" do
      stub_request(:post, "#{base_url}/#{instagram_user_id}/media_publish")
        .with(headers: auth_headers, body: form_body("creation_id" => "container-1"))
        .to_return(status: 200, body: { id: "media-1" }.to_json, headers: json_headers)

      expect(client.publish_container(creation_id: "container-1")).to eq("media-1")
    end

    it "requires a creation id" do
      expect { client.publish_container(creation_id: "") }.to raise_error(ArgumentError, /creation_id/)
    end
  end

  describe "#media_permalink" do
    it "fetches the permalink of a published media" do
      stub_request(:get, "#{base_url}/media-1?fields=permalink")
        .with(headers: auth_headers)
        .to_return(status: 200, body: { id: "media-1", permalink: "https://www.instagram.com/p/abc/" }.to_json,
                   headers: json_headers)

      expect(client.media_permalink(instagram_media_id: "media-1")).to eq("https://www.instagram.com/p/abc/")
    end

    it "returns nil when the permalink is absent" do
      stub_request(:get, "#{base_url}/media-1?fields=permalink")
        .to_return(status: 200, body: { id: "media-1" }.to_json, headers: json_headers)

      expect(client.media_permalink(instagram_media_id: "media-1")).to be_nil
    end
  end

  describe "error handling" do
    it "raises ApiError with status and Graph API code" do
      stub_request(:post, media_url)
        .to_return(status: 400, headers: json_headers,
                   body: { error: { message: "Invalid image URL", code: 100, error_subcode: 33 } }.to_json)

      expect { client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg") }
        .to raise_error(described_class::ApiError) { |error|
          expect(error.message).to include("400", "Invalid image URL")
          expect(error.status).to eq(400)
          expect(error.code).to eq(100)
          expect(error.subcode).to eq(33)
        }
    end

    it "raises RateLimitError on HTTP 429" do
      stub_request(:post, media_url)
        .to_return(status: 429, headers: json_headers,
                   body: { error: { message: "Too many calls", code: 4 } }.to_json)

      expect { client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg") }
        .to raise_error(described_class::RateLimitError) { |error|
          expect(error.status).to eq(429)
          expect(error.code).to eq(4)
        }
    end

    it "raises RateLimitError for Graph API rate limit codes" do
      stub_request(:post, media_url)
        .to_return(status: 400, headers: json_headers,
                   body: { error: { message: "User request limit reached", code: 17 } }.to_json)

      expect { client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg") }
        .to raise_error(described_class::RateLimitError)
    end

    it "raises AuthenticationError for expired tokens" do
      stub_request(:post, media_url)
        .to_return(status: 400, headers: json_headers,
                   body: { error: { message: "Error validating access token", code: 190 } }.to_json)

      expect { client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg") }
        .to raise_error(described_class::AuthenticationError)
    end

    it "raises NetworkError on timeouts" do
      stub_request(:post, media_url).to_timeout

      expect { client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg") }
        .to raise_error(described_class::NetworkError, /Instagram request failed/)
    end

    it "raises ApiError when a failure response has no JSON body" do
      stub_request(:post, media_url).to_return(status: 502, body: "Bad Gateway")

      expect { client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg") }
        .to raise_error(described_class::ApiError, /502/)
    end

    it "redacts the access token from error messages" do
      stub_request(:post, media_url)
        .to_return(status: 400, headers: json_headers,
                   body: { error: { message: "Invalid token #{access_token} in access_token=#{access_token}", code: 100 } }.to_json)

      expect { client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg") }
        .to raise_error(described_class::ApiError) { |error|
          expect(error.message).not_to include(access_token)
          expect(error.message).to include("[REDACTED]")
        }
    end

    it "does not expose the access token in inspect" do
      expect(client.inspect).not_to include(access_token)
      expect(client.inspect).to include("Social::InstagramClient")
    end
  end

  describe "stub mode" do
    it "uses the stub automatically in test when credentials are missing" do
      stub_client = described_class.new

      expect(stub_client.stub?).to be(true)
      expect(stub_client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg"))
        .to start_with("stub_container_")
      expect(stub_client.container_status(container_id: "stub_container_1")).to eq("FINISHED")
      expect(stub_client.publish_container(creation_id: "stub_container_1")).to start_with("stub_media_")
      expect(stub_client.media_permalink(instagram_media_id: "stub_media_1"))
        .to eq("https://www.instagram.com/p/stub_media_1/")
    end

    it "is forced by INSTAGRAM_STUB=true even when credentials are present" do
      ENV["INSTAGRAM_STUB"] = "true"

      expect(client.stub?).to be(true)
      expect(client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg"))
        .to start_with("stub_container_")
    end

    it "is disabled by INSTAGRAM_STUB=false even without credentials" do
      ENV["INSTAGRAM_STUB"] = "false"
      stub_client = described_class.new

      expect(stub_client.stub?).to be(false)
      expect { stub_client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg") }
        .to raise_error(described_class::MissingCredentialsError)
    end

    it "does not fall back to the stub in production" do
      allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))
      production_client = described_class.new

      expect(production_client.stub?).to be(false)
      expect { production_client.create_container(media_type: :image, image_url: "https://cdn.test/a.jpg") }
        .to raise_error(described_class::MissingCredentialsError)
    end

    it "builds a client from a tenant's Instagram credentials" do
      tenant = create(:tenant, instagram_user_id: "999", instagram_access_token: "tenant-token")
      tenant_client = described_class.for_tenant(tenant)

      expect(tenant_client.instagram_user_id).to eq("999")
      expect(tenant_client.stub?).to be(false)

      unconfigured = described_class.for_tenant(create(:tenant))
      expect(unconfigured.stub?).to be(true)
    end
  end
end
