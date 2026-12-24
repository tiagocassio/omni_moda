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
          @post.update!(status: :draft, error_message: nil, ig_container_id: nil)
        end

        Social::PublishProductJob.perform_later(@post.id, @post.tenant_id)
        Result.new(success: true, post: @post)
      end
    end
  end
end
