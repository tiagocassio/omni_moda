# frozen_string_literal: true

module Social
  module Commands
    class MarkPostFailed < ApplicationCommand
      Result = Data.define(:success, :post)

      def initialize(post:, message:)
        @post = post
        @message = message
      end

      def call
        write_transaction do
          @post.update!(status: :failed, error_message: @message.to_s.truncate(1000))
          record_event
        end

        Result.new(success: true, post: @post)
      end

      private

      def record_event
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::SOCIAL_POST_FAILED,
          aggregate_type: "SocialPost",
          aggregate_id: @post.id,
          payload: {
            social_post_id: @post.id,
            product_id: @post.product_id,
            error_message: @post.error_message
          }
        )
      end
    end
  end
end
