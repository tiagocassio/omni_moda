# frozen_string_literal: true

class Ui::LinkButtonComponentPreview < ViewComponent::Preview
  def default
    render Ui::LinkButtonComponent.new(label: I18n.t("design_system.link_button_label"), href: "#")
  end

  def primary
    render Ui::LinkButtonComponent.new(label: I18n.t("design_system.action_label"), href: "#", variant: :primary)
  end

  def outline
    render Ui::LinkButtonComponent.new(label: I18n.t("admin.shared.view"), href: "#", variant: :outline_primary)
  end

  def with_icon
    render Ui::LinkButtonComponent.new(
      label: I18n.t("design_system.action_label"),
      href: "#",
      variant: :primary,
      icon: "tag"
    )
  end

  def disabled
    render Ui::LinkButtonComponent.new(label: I18n.t("design_system.link_button_label"), href: "#", disabled: true)
  end
end
