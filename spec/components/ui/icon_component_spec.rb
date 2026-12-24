# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::IconComponent, type: :component do
  it "renders a decorative Lucide placeholder by default" do
    html = render_inline(described_class.new(name: "search")).to_html

    expect(html).to include("<i")
    expect(html).to include('data-lucide="search"')
    expect(html).to include("h-5 w-5")
    expect(html).to include("aria-hidden=\"true\"")
  end

  it "renders a labeled icon with a size and custom html options" do
    html = render_inline(
      described_class.new(name: "store", size: :xl, label: "Loja", html: { class: "opacity-70" })
    ).to_html

    expect(html).to include("h-8 w-8")
    expect(html).to include("opacity-70")
    expect(html).to include('role="img"')
    expect(html).to include('aria-label="Loja"')
  end

  it "requires a name and a known size" do
    expect { described_class.new(name: "") }.to raise_error(ArgumentError)
    expect { described_class.new(name: "search", size: :huge) }.to raise_error(ArgumentError)
  end
end
