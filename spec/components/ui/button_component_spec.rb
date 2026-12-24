# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::ButtonComponent, type: :component do
  it "renders a primary button with the uniform size" do
    html = render_inline(described_class.new(label: "Salvar")).to_html

    expect(html).to include("btn-primary")
    expect(html).to include("btn-sm")
    expect(html).to include("Salvar")
  end

  it "renders a link when href is given" do
    html = render_inline(described_class.new(label: "Ver", href: "/produtos", variant: :outline)).to_html

    expect(html).to include("<a")
    expect(html).to include('href="/produtos"')
    expect(html).to include("btn-outline")
  end

  it "does not mutate the caller html hash" do
    options = { "class" => "extra", required: true }
    html = render_inline(described_class.new(label: "X", html: options)).to_html

    expect(options).to eq({ "class" => "extra", required: true })
    expect(html).to include("extra")
  end

  it "raises on an unknown variant" do
    expect { described_class.new(label: "X", variant: :nope) }.to raise_error(KeyError)
  end
end
