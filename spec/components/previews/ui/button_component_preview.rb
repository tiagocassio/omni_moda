# frozen_string_literal: true

class Ui::ButtonComponentPreview < ViewComponent::Preview
  def primary
    render Ui::ButtonComponent.new(label: I18n.t("admin.shared.save"), variant: :primary)
  end

  def secondary_link
    render Ui::ButtonComponent.new(label: I18n.t("admin.shared.view"), href: "#", variant: :secondary)
  end

  def ghost
    render Ui::ButtonComponent.new(label: I18n.t("admin.shared.cancel"), variant: :ghost, type: "button")
  end

  def error
    render Ui::ButtonComponent.new(label: I18n.t("admin.shared.delete"), variant: :error, type: "button")
  end
end
