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

  def soft
    render Ui::ButtonComponent.new(label: I18n.t("admin.shared.cancel"), variant: :soft, type: "button")
  end

  def dash
    render Ui::ButtonComponent.new(label: I18n.t("admin.shared.view"), variant: :dash, type: "button")
  end

  def with_icon
    render Ui::ButtonComponent.new(label: I18n.t("admin.shared.save"), variant: :primary, icon: "save")
  end

  def loading
    render Ui::ButtonComponent.new(label: I18n.t("admin.shared.save"), loading: true, type: "button")
  end

  def disabled
    render Ui::ButtonComponent.new(label: I18n.t("admin.shared.delete"), variant: :error, disabled: true, type: "button")
  end

  def large_block
    render Ui::ButtonComponent.new(label: I18n.t("admin.shared.save"), size: :lg, block: true)
  end
end
