# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::PageHeaderComponent, type: :component do
  it "renders title, subtitle and actions" do
    html = render_inline(
      described_class.new(title: "Produtos", subtitle: "Gerencie o catálogo", html: { class: "mb-4" })
    ) { "Ação" }.to_html

    expect(html).to include("<header")
    expect(html).to include("mb-4")
    expect(html).to include("<h1")
    expect(html).to include("Produtos")
    expect(html).to include("Gerencie o catálogo")
    expect(html).to include("border-b border-base-300")
    expect(html).to include("font-display")
    expect(html).to include("justify-end")
    expect(html).to include("Ação")
  end

  it "omits subtitle and actions when absent" do
    html = render_inline(described_class.new(title: "Produtos")).to_html

    expect(html).not_to include("<p")
    expect(html).not_to include("Ação")
  end
end
