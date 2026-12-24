# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::BadgeComponent, type: :component do
  it "renders the DaisyUI badge classes and text" do
    html = render_inline(described_class.new(text: "Publicado", variant: :success)).to_html

    expect(html).to include("badge-success")
    expect(html).to include("badge-sm")
    expect(html).to include("Publicado")
  end

  it "supports block content" do
    html = render_inline(described_class.new(variant: :outline)) { "Conteúdo" }.to_html

    expect(html).to include("Conteúdo")
    expect(html).to include("badge-outline")
  end

  it "raises on an unknown variant or size" do
    expect { described_class.new(text: "X", variant: :nope) }.to raise_error(KeyError)
    expect { described_class.new(text: "X", size: :huge) }.to raise_error(ArgumentError, /badge size/)
  end
end
