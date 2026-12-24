# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::CardComponent, type: :component do
  it "renders the title, subtitle and content inside a card" do
    html = render_inline(
      described_class.new(title: "Título", subtitle: "Subtítulo")
    ) { "Conteúdo" }.to_html

    expect(html).to include("card bg-white border border-base-300 shadow-none")
    expect(html).to include("font-display")
    expect(html).to include("Título")
    expect(html).to include("Subtítulo")
    expect(html).to include("Conteúdo")
  end

  it "supports compact padding" do
    html = render_inline(described_class.new(padding: :compact)) { "Conteúdo" }.to_html

    expect(html).to include("gap-3 p-4")
  end

  it "supports bordered, dashed and sized cards" do
    bordered = render_inline(described_class.new(variant: :bordered, size: :lg)) { "Conteúdo" }.to_html
    dashed = render_inline(described_class.new(variant: :dashed, size: :sm)) { "Conteúdo" }.to_html

    expect(bordered).to include("card-border")
    expect(bordered).to include("card-lg")
    expect(bordered).to include("shadow-none")
    expect(bordered).not_to include("shadow-sm")
    expect(dashed).to include("card-dash")
    expect(dashed).to include("card-sm")
  end

  it "raises on an unknown padding, variant or size" do
    expect { described_class.new(padding: :huge) }.to raise_error(ArgumentError, /padding/)
    expect { described_class.new(variant: :nope) }.to raise_error(KeyError)
    expect { described_class.new(size: :huge) }.to raise_error(KeyError)
  end
end
