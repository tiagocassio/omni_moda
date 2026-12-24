# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::CheckboxFieldComponent, type: :component do
  def form_builder(object)
    ActionView::Helpers::FormBuilder.new(:product, object, ActionController::Base.new.view_context, {})
  end

  it "renders a checked checkbox with label and hint" do
    html = render_inline(
      described_class.new(
        form: form_builder(Product.new(active: true)),
        attribute: :active,
        label: "Produto ativo",
        hint: "Exibir na vitrine"
      )
    ).to_html

    expect(html).to include('type="checkbox"')
    expect(html).to include("checkbox checkbox-sm rounded-sm")
    expect(html).to include("checked")
    expect(html).to include("Produto ativo")
    expect(html).to include("Exibir na vitrine")
  end

  it "renders an unchecked checkbox with errors" do
    product = Product.new(active: false)
    product.errors.add(:active, "é obrigatório")
    html = render_inline(described_class.new(form: form_builder(product), attribute: :active, label: "Ativo")).to_html

    expect(html).not_to include("checked=\"checked\"")
    expect(html).to include("é obrigatório")
  end
end
