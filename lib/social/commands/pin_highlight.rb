# frozen_string_literal: true

module Social
  module Commands
    class PinHighlight < ApplicationCommand
      Result = Data.define(:success, :post)

      def initialize(post:)
        @post = post
      end

      def call
        Social::Errors::InvalidTransitionError.raise!(:only_stories) unless @post.stories?

        write_transaction do
          @post.update!(highlight_pinned_at: Time.current)
          record_event(
            OmniModa::KafkaTopics::SOCIAL_HIGHLIGHT_PINNED,
            social_post_id: @post.id,
            product_id: @post.product_id,
            highlight_category: @post.highlight_category,
            highlight_pinned_at: @post.highlight_pinned_at&.iso8601
          )
        end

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
