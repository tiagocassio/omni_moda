module Admin
  module SocialPostsHelper
    STATUS_BADGE_CLASSES = {
      "draft" => "badge-ghost",
      "creating_container" => "badge-info",
      "processing" => "badge-warning",
      "published" => "badge-success",
      "failed" => "badge-error"
    }.freeze

    def admin_social_post_status_badge_class(post)
      STATUS_BADGE_CLASSES.fetch(post.status.to_s, "badge-ghost")
    end
  end
end
