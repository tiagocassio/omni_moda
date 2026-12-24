# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::SelectFieldComponent, type: :component do
  def form_builder(object = Product.new(category: "Vestidos"))
    ActionView::Helpers::FormBuilder.new(:product, object, ActionController::Base.new.view_context, {})
  end

  it "renders a select with choices, selected value, blank option and hint" do
    html = render_inline(
      described_class.new(
        form: form_builder,
        attribute: :category,
        label: "Categoria",
        choices: [ [ "Vestidos", "Vestidos" ], [ "Acessórios", "Acessórios" ] ],
        include_blank: "Selecione",
        hint: "Escolha a categoria",
        required: true
      )
    ).to_html

    expect(html).to include("<select")
    expect(html).to include('id="product_category"')
    expect(html).to include("select select-sm rounded-md w-full")
    expect(html).to include("uppercase tracking-wide text-accent")
    expect(html).to include("Selecione")
    expect(html).to include("Escolha a categoria")
    expect(html).to include("required")
    expect(html).to match(/<option selected="selected" value="Vestidos">Vestidos<\/option>/)
  end

  it "renders errors on the attribute" do
    product = Product.new
    product.errors.add(:category, "é obrigatória")
    html = render_inline(
      described_class.new(form: form_builder(product), attribute: :category, label: "Categoria", choices: [])
    ).to_html

    expect(html).to include("é obrigatória")
  end
end
