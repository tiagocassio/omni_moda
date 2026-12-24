# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::ButtonComponent, type: :component do
  it "renders a primary button with the uniform size" do
    html = render_inline(described_class.new(label: "Salvar")).to_html

    expect(html).to include("btn-primary")
    expect(html).to include("btn-sm")
    expect(html).to include("Salvar")
    expect(html).to include("shadow-none")
  end

  it "renders a link when href is given" do
    html = render_inline(described_class.new(label: "Ver", href: "/produtos", variant: :outline)).to_html

    expect(html).to include("<a")
    expect(html).to include('href="/produtos"')
    expect(html).to include("btn-outline")
  end

  it "supports DaisyUI styles, sizes, loading and modifiers" do
    html = render_inline(
      described_class.new(label: "Enviar", variant: :soft_primary, size: :lg, loading: true, wide: true)
    ).to_html

    expect(html).to include("btn-soft")
    expect(html).to include("btn-primary")
    expect(html).to include("btn-lg")
    expect(html).to include("btn-wide")
    expect(html).to include("loading-spinner")
    expect(html).to include('aria-busy="true"')
  end

  it "renders a disabled button and a disabled link" do
    button_html = render_inline(described_class.new(label: "X", disabled: true)).to_html
    link_html = render_inline(described_class.new(label: "X", href: "/x", disabled: true)).to_html

    expect(button_html).to include("disabled")
    expect(link_html).to include('aria-disabled="true"')
    expect(link_html).to include('tabindex="-1"')
  end

  it "does not mutate the caller html hash" do
    options = { "class" => "extra", required: true }
    html = render_inline(described_class.new(label: "X", html: options)).to_html

    expect(options).to eq({ "class" => "extra", required: true })
    expect(html).to include("extra")
  end

  it "renders an icon before the label" do
    html = render_inline(described_class.new(label: "Salvar peça", icon: "save")).to_html

    expect(html).to include('data-lucide="save"')
    expect(html).to include("Salvar peça")
  end

  it "raises on an unknown variant or size" do
    expect { described_class.new(label: "X", variant: :nope) }.to raise_error(KeyError)
    expect { described_class.new(label: "X", size: :huge) }.to raise_error(KeyError)
  end
end
