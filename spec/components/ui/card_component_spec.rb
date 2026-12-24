# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::CardComponent, type: :component do
  it "renders the title, subtitle and content inside a card" do
    html = render_inline(
      described_class.new(title: "Título", subtitle: "Subtítulo")
    ) { "Conteúdo" }.to_html

    expect(html).to include("card bg-base-100 shadow-sm")
    expect(html).to include("Título")
    expect(html).to include("Subtítulo")
    expect(html).to include("Conteúdo")
  end

  it "supports compact padding" do
    html = render_inline(described_class.new(padding: :compact)) { "Conteúdo" }.to_html

    expect(html).to include("gap-3 p-4")
  end

  it "raises on an unknown padding" do
    expect { described_class.new(padding: :huge) }.to raise_error(ArgumentError, /padding/)
  end
end
