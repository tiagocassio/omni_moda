# frozen_string_literal: true

class Ui::IconComponentPreview < ViewComponent::Preview
  def default
    render Ui::IconComponent.new(name: "info")
  end

  def labeled
    render Ui::IconComponent.new(name: "search", label: I18n.t("design_system.icon_label"))
  end

  def large
    render Ui::IconComponent.new(name: "store", size: :xl)
  end

  def retail
    render Ui::IconComponent.new(name: "shirt", size: :xl)
  end
end
