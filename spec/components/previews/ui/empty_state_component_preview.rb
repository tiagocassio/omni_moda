# frozen_string_literal: true

class Ui::EmptyStateComponentPreview < ViewComponent::Preview
  def default
    render Ui::EmptyStateComponent.new(
      title: I18n.t("design_system.empty_title"),
      description: I18n.t("design_system.empty_description")
    )
  end

  def with_action
    action = Ui::LinkButtonComponent.new(
      label: I18n.t("design_system.empty_action"),
      href: "#",
      variant: :primary,
      icon: "plus"
    ).render_in(ActionController::Base.new.view_context)
    render Ui::EmptyStateComponent.new(
      title: I18n.t("design_system.empty_title"),
      description: I18n.t("design_system.empty_description")
    ).with_content(action)
  end
end
