# frozen_string_literal: true

module Social
  module Commands
    class CreatePost < ApplicationCommand
      Result = Data.define(:success, :social_post)

      def initialize(social_post:)
        @social_post = social_post
      end

      def call
        allowed_ids = @social_post.product&.photos&.attachments&.map(&:id) || []
        @social_post.photo_attachment_ids = Array(@social_post.photo_attachment_ids) & allowed_ids

        success = false

        write_transaction do
          success = @social_post.save
          record_created_event if success
        end

        if success
          Social::PublishProductJob.perform_later(@social_post.id, @social_post.tenant_id)
        end

        Result.new(success: success, social_post: @social_post)
      end

      private

      def record_created_event
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::SOCIAL_POST_CREATED,
          aggregate_type: "SocialPost",
          aggregate_id: @social_post.id,
          payload: {
            social_post_id: @social_post.id,
            product_id: @social_post.product_id,
            media_type: @social_post.media_type
          }
        )
      end
    end
  end
end
