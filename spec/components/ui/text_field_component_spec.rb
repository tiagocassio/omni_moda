# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::TextFieldComponent, type: :component do
  def form_builder(object = Product.new)
    ActionView::Helpers::FormBuilder.new(:product, object, ActionController::Base.new.view_context, {})
  end

  it "renders a labeled small input with hint and required marker" do
    html = render_inline(
      described_class.new(
        form: form_builder,
        attribute: :name,
        label: "Nome",
        hint: "Nome curto",
        required: true,
        input_html: { placeholder: "Vestido" }
      )
    ).to_html

    expect(html).to include("<fieldset")
    expect(html).to include('for="product_name"')
    expect(html).to include('id="product_name"')
    expect(html).to include("input input-sm rounded-md w-full")
    expect(html).to include("uppercase tracking-wide text-accent")
    expect(html).to include("Nome curto")
    expect(html).to include('placeholder="Vestido"')
    expect(html).to include("required")
  end

  it "supports text areas and renders validation errors" do
    product = Product.new
    product.errors.add(:description, "não pode ficar em branco")
    html = render_inline(
      described_class.new(form: form_builder(product), attribute: :description, label: "Descrição",
                          input_type: :text_area)
    ).to_html

    expect(html).to include("<textarea")
    expect(html).to include("textarea rounded-md w-full")
    expect(html).to include("não pode ficar em branco")
  end

  it "raises on an unknown input type" do
    expect do
      described_class.new(form: form_builder, attribute: :name, label: "Nome", input_type: :unknown)
    end.to raise_error(ArgumentError)
  end
end
