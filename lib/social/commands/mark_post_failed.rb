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
        end

        Result.new(success: true, post: @post)
      end
    end
  end
end
