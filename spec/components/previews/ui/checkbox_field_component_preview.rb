# frozen_string_literal: true

class Ui::CheckboxFieldComponentPreview < ViewComponent::Preview
  def checked
    render Ui::CheckboxFieldComponent.new(
      form: form_builder(Product.new(active: true)),
      attribute: :active,
      label: I18n.t("design_system.checkbox_label"),
      hint: I18n.t("design_system.checkbox_hint")
    )
  end

  def unchecked
    render Ui::CheckboxFieldComponent.new(
      form: form_builder(Product.new(active: false)),
      attribute: :active,
      label: I18n.t("design_system.checkbox_label")
    )
  end

  private

  def form_builder(object)
    ActionView::Helpers::FormBuilder.new(:product, object, ActionController::Base.new.view_context, {})
  end
end
