# frozen_string_literal: true

module Social
  module Commands
    class RetryPublish < ApplicationCommand
      Result = Data.define(:success, :post)

      def initialize(post:)
        @post = post
      end

      def call
        Social::Errors::InvalidTransitionError.raise!(:only_failed) unless @post.failed?

        write_transaction do
          @post.update!(status: :draft, error_message: nil, instagram_container_id: nil)
          record_event(
            OmniModa::KafkaTopics::SOCIAL_POST_RETRY_REQUESTED,
            social_post_id: @post.id,
            product_id: @post.product_id
          )
        end

        Social::PublishProductJob.perform_later(@post.id, @post.tenant_id)
        Result.new(success: true, post: @post)
      end

      private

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
