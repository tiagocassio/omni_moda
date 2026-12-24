# frozen_string_literal: true

class Ui::PageHeaderComponentPreview < ViewComponent::Preview
  def default
    render Ui::PageHeaderComponent.new(
      title: I18n.t("design_system.page_title"),
      subtitle: I18n.t("design_system.page_subtitle")
    )
  end

  def with_action
    render(Ui::PageHeaderComponent.new(
      title: I18n.t("design_system.page_title"),
      subtitle: I18n.t("design_system.page_subtitle")
    )) do
      I18n.t("design_system.action_label")
    end
  end
end
