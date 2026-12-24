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
        end

        Result.new(success: true, post: @post)
      end
    end
  end
end
