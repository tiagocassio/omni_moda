# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::FormCardComponent, type: :component do
  it "renders a titled form card with content" do
    html = render_inline(
      described_class.new(title: "Dados do produto", subtitle: "Preencha os campos", padding: :compact)
    ) { "Campos" }.to_html

    expect(html).to include("<section")
    expect(html).to include("card bg-white border border-base-300 shadow-none")
    expect(html).to include("font-display")
    expect(html).to include("p-4")
    expect(html).to include("Dados do produto")
    expect(html).to include("Preencha os campos")
    expect(html).to include("Campos")
  end

  it "supports a bordered variant and raises on unknown options" do
    html = render_inline(described_class.new(title: "Form", variant: :bordered)).to_html

    expect(html).to include("card-border")
    expect(html).to include("shadow-none")
    expect(html).not_to include("shadow-sm")
    expect { described_class.new(variant: :unknown) }.to raise_error(KeyError)
    expect { described_class.new(padding: :unknown) }.to raise_error(KeyError)
  end
end
