# frozen_string_literal: true

class Ui::BadgeComponentPreview < ViewComponent::Preview
  def neutral
    render Ui::BadgeComponent.new(text: I18n.t("admin.social_posts.index.statuses.draft"), variant: :neutral)
  end

  def success
    render Ui::BadgeComponent.new(text: I18n.t("admin.social_posts.index.statuses.published"), variant: :success)
  end

  def warning
    render Ui::BadgeComponent.new(text: I18n.t("admin.social_posts.index.statuses.processing"), variant: :warning)
  end

  def error
    render Ui::BadgeComponent.new(text: I18n.t("admin.social_posts.index.statuses.failed"), variant: :error)
  end

  def outline
    render Ui::BadgeComponent.new(text: I18n.t("admin.social_posts.index.media_types.image"), variant: :outline)
  end
end
