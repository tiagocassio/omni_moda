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
        end

        if success
          Social::PublishProductJob.perform_later(@social_post.id, @social_post.tenant_id)
        end

        Result.new(success: success, social_post: @social_post)
      end
    end
  end
end
