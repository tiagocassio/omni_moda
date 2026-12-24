# frozen_string_literal: true

module Social
  module Commands
    # Runs the official Instagram two-step publishing flow for a SocialPost:
    # create the media container (IMAGE, CAROUSEL with children, REELS or
    # STORIES), poll its status and publish it when FINISHED.
    #
    # The job drives tenant context, re-enqueueing of polls and API retries;
    # this command owns every state transition and returns the resulting
    # outcome (:published, :failed or :poll_requested).
    class PublishProduct < ApplicationCommand
      MAX_POLL_ATTEMPTS = 10

      Result = Data.define(:outcome, :post)

      def initialize(post:, tenant:, poll_attempts: 0)
        @post = post
        @tenant = tenant
        @poll_attempts = poll_attempts
      end

      def call
        outcome = nil

        write_transaction do
          outcome = publish
        end

        Result.new(outcome: outcome, post: @post)
      end

      private

      def publish
        @client = Social::InstagramClient.for_tenant(@tenant)

        unless @client.stub?
          problem = media_problem
          return mark_failed(problem) if problem
        end

        @post.update!(status: :creating_container, error_message: nil) unless @post.instagram_container_id.present?
        container_id = @post.instagram_container_id.presence || create_container
        @post.update!(instagram_container_id: container_id, status: :processing)

        status_code = @client.container_status(container_id: container_id,
                                               access_token: @tenant.instagram_access_token)

        case status_code
        when "FINISHED"
          finalize(container_id)
        when "IN_PROGRESS"
          schedule_poll
        when "ERROR"
          mark_failed(I18n.t("social.posts.errors.media_error"))
        when "EXPIRED"
          mark_failed(I18n.t("social.posts.errors.media_expired"))
        else
          mark_failed(I18n.t("social.posts.errors.unexpected_status", status: status_code))
        end
      rescue Social::InstagramClient::RateLimitError, Social::InstagramClient::NetworkError
        raise
      rescue Social::InstagramClient::ConfigurationError, Social::Urls::ConfigurationError
        mark_failed(I18n.t("social.posts.errors.not_configured"))
      rescue Social::InstagramClient::Error => e
        mark_failed(e.message)
      end

      def create_container
        case @post.media_type
        when "carousel"
          children = image_urls.map do |url|
            @client.create_container(media_type: :image, image_url: url, is_carousel_item: true)
          end
          @client.create_container(media_type: :carousel, children: children, caption: caption_for)
        when "reels"
          @client.create_container(media_type: :reels, video_url: @post.video_url, caption: caption_for)
        when "stories"
          @client.create_container(media_type: :stories, video_url: @post.video_url.presence,
                                   image_url: @post.video_url.present? ? nil : image_urls.first)
        else
          @client.create_container(media_type: :image, image_url: image_urls.first, caption: caption_for)
        end
      end

      def finalize(container_id)
        media_id = @client.publish_container(creation_id: container_id)
        attributes = {
          status: :published,
          instagram_media_id: media_id,
          permalink: fetch_permalink(media_id),
          published_at: Time.current,
          error_message: nil
        }
        attributes[:highlight_category] = default_highlight_category if @post.stories?

        @post.update!(attributes)
        record_event(
          OmniModa::KafkaTopics::SOCIAL_POST_PUBLISHED,
          social_post_id: @post.id,
          product_id: @post.product_id,
          instagram_media_id: @post.instagram_media_id,
          permalink: @post.permalink,
          published_at: @post.published_at&.iso8601
        )
        :published
      end

      def fetch_permalink(media_id)
        @client.media_permalink(instagram_media_id: media_id)
      rescue Social::InstagramClient::Error
        nil
      end

      def default_highlight_category
        @post.highlight_category.presence || @post.product&.category.presence ||
          I18n.t("social.highlights.default_category")
      end

      def schedule_poll
        if @poll_attempts >= MAX_POLL_ATTEMPTS
          mark_failed(I18n.t("social.posts.errors.media_timeout"))
        else
          :poll_requested
        end
      end

      def caption_for
        @post.caption.presence || Social::CaptionBuilder.call(product: @post.product, tenant: @tenant)
      end

      def image_urls
        @post.selected_photo_attachments.map { |attachment| Social::Urls.media_url(attachment) }
      end

      def media_problem
        case @post.media_type
        when "image"
          I18n.t("social.posts.errors.no_photos") if image_urls.empty?
        when "carousel"
          I18n.t("social.posts.errors.carousel_needs_photos") if image_urls.size < 2
        when "reels"
          I18n.t("social.posts.errors.reels_needs_video") if @post.video_url.blank?
        when "stories"
          I18n.t("social.posts.errors.no_photos") if @post.video_url.blank? && image_urls.empty?
        end
      end

      def mark_failed(message)
        error_message = message.to_s.truncate(1000)
        @post.update!(status: :failed, error_message: error_message)
        record_event(
          OmniModa::KafkaTopics::SOCIAL_POST_FAILED,
          social_post_id: @post.id,
          product_id: @post.product_id,
          error_message: error_message
        )
        :failed
      end

      def record_event(event_type, payload)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: event_type,
          aggregate_type: "SocialPost",
          aggregate_id: @post.id,
          payload: payload
        )
      end
    end
  end
end
