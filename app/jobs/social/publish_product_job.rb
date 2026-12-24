module Social
  # Publishes a SocialPost to Instagram using the official two-step Content
  # Publishing flow: create a media container, poll its status until FINISHED,
  # then publish the container and store the resulting media id and permalink.
  #
  # Polling is driven by re-enqueueing this job with a backoff, never by sleeping
  # inside the worker. Rate limits and network errors are retried with backoff;
  # once retries are exhausted (or any other API error happens) the post is
  # marked failed with a sanitized error message.
  class PublishProductJob < ApplicationJob
    queue_as :default

    MAX_POLL_ATTEMPTS = 10
    POLL_INTERVAL = 10.seconds

    retry_on Social::InstagramClient::RateLimitError, wait: :polynomially_longer, attempts: 5 do |job, error|
      job.fail_permanently(job.arguments[0], job.arguments[1], error)
    end

    retry_on Social::InstagramClient::NetworkError, wait: :polynomially_longer, attempts: 5 do |job, error|
      job.fail_permanently(job.arguments[0], job.arguments[1], error)
    end

    def perform(social_post_id, tenant_id, poll_attempts = 0)
      tenant = Tenant.find_by(id: tenant_id)
      return if tenant.nil?

      outcome = TenantContext.with_tenant(tenant) do
        post = tenant.social_posts.find_by(id: social_post_id)
        next :skip if post.nil? || post.published?

        publish(post, tenant, poll_attempts)
      end

      if outcome == :poll_requested
        self.class.set(wait: POLL_INTERVAL).perform_later(social_post_id, tenant_id, poll_attempts + 1)
      end
    end

    # Invoked by the retry_on blocks once the retry attempts are exhausted.
    def fail_permanently(social_post_id, tenant_id, error)
      tenant = Tenant.find_by(id: tenant_id)
      return if tenant.nil?

      TenantContext.with_tenant(tenant) do
        post = tenant.social_posts.find_by(id: social_post_id)
        mark_failed(post, error.message) if post
      end
    end

    private

    def publish(post, tenant, poll_attempts)
      client = Social::InstagramClient.for_tenant(tenant)

      unless client.stub?
        problem = media_problem(post)
        return mark_failed(post, problem) if problem
      end

      post.update!(status: :creating_container, error_message: nil) unless post.ig_container_id.present?
      container_id = post.ig_container_id.presence || create_container(post, tenant, client)
      post.update!(ig_container_id: container_id, status: :processing)

      status_code = client.container_status(container_id: container_id, access_token: tenant.instagram_access_token)

      case status_code
      when "FINISHED"
        finalize(post, client, container_id)
      when "IN_PROGRESS"
        schedule_poll(post, poll_attempts)
      when "ERROR"
        mark_failed(post, I18n.t("social.posts.errors.media_error"))
      when "EXPIRED"
        mark_failed(post, I18n.t("social.posts.errors.media_expired"))
      else
        mark_failed(post, I18n.t("social.posts.errors.unexpected_status", status: status_code))
      end
    rescue Social::InstagramClient::RateLimitError, Social::InstagramClient::NetworkError
      raise
    rescue Social::InstagramClient::ConfigurationError, Social::Urls::ConfigurationError
      mark_failed(post, I18n.t("social.posts.errors.not_configured"))
    rescue Social::InstagramClient::Error => e
      mark_failed(post, e.message)
    end

    def create_container(post, tenant, client)
      case post.media_type
      when "carousel"
        children = image_urls(post).map do |url|
          client.create_container(media_type: :image, image_url: url, is_carousel_item: true)
        end
        client.create_container(media_type: :carousel, children: children, caption: caption_for(post, tenant))
      when "reels"
        client.create_container(media_type: :reels, video_url: post.video_url, caption: caption_for(post, tenant))
      when "stories"
        client.create_container(media_type: :stories, video_url: post.video_url.presence,
                                image_url: post.video_url.present? ? nil : image_urls(post).first)
      else
        client.create_container(media_type: :image, image_url: image_urls(post).first,
                                caption: caption_for(post, tenant))
      end
    end

    def finalize(post, client, container_id)
      media_id = client.publish_container(creation_id: container_id)
      attributes = {
        status: :published,
        ig_media_id: media_id,
        permalink: fetch_permalink(client, media_id),
        published_at: Time.current,
        error_message: nil
      }
      attributes[:highlight_category] = default_highlight_category(post) if post.stories?

      post.update!(attributes)
      true
    end

    def fetch_permalink(client, media_id)
      client.media_permalink(ig_media_id: media_id)
    rescue Social::InstagramClient::Error
      nil
    end

    def default_highlight_category(post)
      post.highlight_category.presence || post.product&.category.presence ||
        I18n.t("social.highlights.default_category")
    end

    def schedule_poll(post, poll_attempts)
      if poll_attempts >= MAX_POLL_ATTEMPTS
        mark_failed(post, I18n.t("social.posts.errors.media_timeout"))
      else
        :poll_requested
      end
    end

    def caption_for(post, tenant)
      post.caption.presence || Social::CaptionBuilder.call(product: post.product, tenant: tenant)
    end

    def image_urls(post)
      post.selected_photo_attachments.map { |attachment| Social::Urls.media_url(attachment) }
    end

    def media_problem(post)
      case post.media_type
      when "image"
        I18n.t("social.posts.errors.no_photos") if image_urls(post).empty?
      when "carousel"
        I18n.t("social.posts.errors.carousel_needs_photos") if image_urls(post).size < 2
      when "reels"
        I18n.t("social.posts.errors.reels_needs_video") if post.video_url.blank?
      when "stories"
        I18n.t("social.posts.errors.no_photos") if post.video_url.blank? && image_urls(post).empty?
      end
    end

    def mark_failed(post, message)
      post.update!(status: :failed, error_message: message.to_s.truncate(1000))
      false
    end
  end
end
