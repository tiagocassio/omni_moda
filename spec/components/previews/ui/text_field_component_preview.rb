# frozen_string_literal: true

class Ui::TextFieldComponentPreview < ViewComponent::Preview
  def default
    render Ui::TextFieldComponent.new(
      form: form_builder,
      attribute: :name,
      label: I18n.t("design_system.field_label"),
      hint: I18n.t("design_system.field_hint")
    )
  end

  def required
    render Ui::TextFieldComponent.new(
      form: form_builder,
      attribute: :name,
      label: I18n.t("design_system.field_label"),
      required: true
    )
  end

  def text_area
    render Ui::TextFieldComponent.new(
      form: form_builder,
      attribute: :description,
      label: I18n.t("admin.products.form.description"),
      input_type: :text_area
    )
  end

  def with_errors
    product = Product.new
    product.errors.add(:name, I18n.t("design_system.required_error"))
    render Ui::TextFieldComponent.new(form: form_builder(product), attribute: :name,
                                      label: I18n.t("design_system.field_label"))
  end

  private

  def form_builder(object = Product.new)
    ActionView::Helpers::FormBuilder.new(:product, object, ActionController::Base.new.view_context, {})
  end
end
