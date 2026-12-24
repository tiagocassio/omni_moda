# frozen_string_literal: true

class Ui::CardComponentPreview < ViewComponent::Preview
  def default
    render Ui::CardComponent.new(
      title: I18n.t("dashboard.show.title"),
      subtitle: I18n.t("dashboard.show.store_label")
    ) do
      I18n.t("dashboard.show.manage_catalog")
    end
  end

  def compact
    render Ui::CardComponent.new(
      title: I18n.t("admin.social_posts.index.highlights_title"),
      subtitle: I18n.t("admin.social_posts.index.highlights_hint"),
      padding: :compact
    ) do
      I18n.t("admin.social_posts.index.highlights_empty")
    end
  end
end
