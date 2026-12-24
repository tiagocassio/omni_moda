# frozen_string_literal: true

class Ui::SelectFieldComponentPreview < ViewComponent::Preview
  def default
    render Ui::SelectFieldComponent.new(
      form: form_builder(Product.new(category: "Vestidos")),
      attribute: :category,
      label: I18n.t("design_system.select_label"),
      choices: choices,
      include_blank: I18n.t("design_system.choose"),
      hint: I18n.t("design_system.select_hint")
    )
  end

  def required
    render Ui::SelectFieldComponent.new(
      form: form_builder,
      attribute: :category,
      label: I18n.t("design_system.select_label"),
      choices: choices,
      required: true
    )
  end

  private

  def choices
    [
      [ I18n.t("design_system.option_a"), "Vestidos" ],
      [ I18n.t("design_system.option_b"), "Acessórios" ]
    ]
  end

  def form_builder(object = Product.new)
    ActionView::Helpers::FormBuilder.new(:product, object, ActionController::Base.new.view_context, {})
  end
end
