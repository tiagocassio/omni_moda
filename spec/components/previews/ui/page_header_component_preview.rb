# frozen_string_literal: true

class Ui::PageHeaderComponentPreview < ViewComponent::Preview
  def default
    render Ui::PageHeaderComponent.new(
      title: I18n.t("design_system.page_title"),
      subtitle: I18n.t("design_system.page_subtitle")
    )
  end

  def with_action
    action = Ui::LinkButtonComponent.new(
      label: I18n.t("design_system.action_label"),
      href: "#",
      variant: :primary,
      icon: "plus"
    ).render_in(ActionController::Base.new.view_context)
    render Ui::PageHeaderComponent.new(
      title: I18n.t("design_system.page_title"),
      subtitle: I18n.t("design_system.page_subtitle")
    ).with_content(action)
  end
end
