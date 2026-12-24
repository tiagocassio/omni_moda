module Admin
  module SocialPostsHelper
    STATUS_BADGE_CLASSES = {
      "draft" => "badge-ghost",
      "creating_container" => "badge-info",
      "processing" => "badge-warning",
      "published" => "badge-success",
      "failed" => "badge-error"
    }.freeze

    STATUS_BADGE_VARIANTS = {
      "draft" => :ghost,
      "creating_container" => :info,
      "processing" => :warning,
      "published" => :success,
      "failed" => :error
    }.freeze

    def admin_social_post_status_badge_class(post)
      STATUS_BADGE_CLASSES.fetch(post.status.to_s, "badge-ghost")
    end

    def admin_social_post_status_badge_variant(post)
      STATUS_BADGE_VARIANTS.fetch(post.status.to_s, :ghost)
    end
  end
end
