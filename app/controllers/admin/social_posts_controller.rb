module Admin
  class SocialPostsController < BaseController
    before_action :set_social_post, only: %i[pin_highlight retry_publish]

    def index
      authorize SocialPost

      @social_posts = Current.tenant.social_posts.includes(:product).recent
      @pending_highlights = Current.tenant.social_posts.pending_highlights.includes(:product)
    end

    def create
      product = Current.tenant.products.find(params.require(:social_post)[:product_id])
      attributes = social_post_params
      attributes[:photo_attachment_ids] = attributes[:photo_attachment_ids] & product.photos.attachments.map(&:id)

      @social_post = Current.tenant.social_posts.build(attributes.merge(product: product))
      authorize @social_post

      if @social_post.save
        Social::PublishProductJob.perform_later(@social_post.id, Current.tenant.id)
        redirect_to admin_social_posts_path, notice: t("admin.social_posts.flash.queued")
      else
        redirect_to admin_product_path(product), alert: @social_post.errors.full_messages.to_sentence
      end
    end

    def pin_highlight
      authorize @social_post

      unless @social_post.stories?
        return redirect_to(admin_social_posts_path, alert: t("admin.social_posts.flash.only_stories"))
      end

      @social_post.update!(highlight_pinned_at: Time.current)

      respond_to do |format|
        format.turbo_stream do
          pending_highlights = Current.tenant.social_posts.pending_highlights.includes(:product)
          render turbo_stream: [
            turbo_stream.replace(
              "pending_highlights",
              partial: "admin/social_posts/pending_highlights",
              locals: { pending_highlights: pending_highlights }
            ),
            turbo_stream.replace(
              helpers.dom_id(@social_post),
              partial: "admin/social_posts/social_post",
              locals: { post: @social_post }
            )
          ]
        end
        format.html do
          redirect_to admin_social_posts_path,
                      notice: t("admin.social_posts.flash.highlight_pinned", category: @social_post.highlight_category)
        end
      end
    end

    def retry_publish
      authorize @social_post

      unless @social_post.failed?
        return redirect_to(admin_social_posts_path, alert: t("admin.social_posts.flash.only_failed"))
      end

      @social_post.update!(status: :draft, error_message: nil, ig_container_id: nil)
      Social::PublishProductJob.perform_later(@social_post.id, Current.tenant.id)
      redirect_to admin_social_posts_path, notice: t("admin.social_posts.flash.requeued")
    end

    private

    def set_social_post
      @social_post = Current.tenant.social_posts.includes(:product).find(params[:id])
    end

    def social_post_params
      attributes = params.require(:social_post).permit(:media_type, :caption, :video_url, photo_attachment_ids: [])
      attributes[:photo_attachment_ids] = Array(attributes[:photo_attachment_ids]).reject(&:blank?).map(&:to_i).uniq
      attributes
    end
  end
end
