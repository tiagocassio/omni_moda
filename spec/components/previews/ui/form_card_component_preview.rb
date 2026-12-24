# frozen_string_literal: true

class Ui::FormCardComponentPreview < ViewComponent::Preview
  def default
    render(Ui::FormCardComponent.new(
      title: I18n.t("design_system.form_title"),
      subtitle: I18n.t("design_system.form_subtitle")
    )) do
      I18n.t("design_system.field_hint")
    end
  end

  def bordered
    render(Ui::FormCardComponent.new(
      title: I18n.t("design_system.form_title"),
      variant: :bordered,
      padding: :compact
    )) do
      I18n.t("design_system.field_hint")
    end
  end
end
