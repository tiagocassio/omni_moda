# frozen_string_literal: true

class Ui::EmptyStateComponentPreview < ViewComponent::Preview
  def default
    render Ui::EmptyStateComponent.new(
      title: I18n.t("design_system.empty_title"),
      description: I18n.t("design_system.empty_description")
    )
  end

  def with_action
    render(Ui::EmptyStateComponent.new(
      title: I18n.t("design_system.empty_title"),
      description: I18n.t("design_system.empty_description")
    )) do
      I18n.t("design_system.empty_action")
    end
  end
end
