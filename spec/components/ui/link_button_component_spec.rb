# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::LinkButtonComponent, type: :component do
  it "renders a link styled as a small ghost button by default" do
    html = render_inline(described_class.new(label: "Ver", href: "/produtos")).to_html

    expect(html).to include("<a")
    expect(html).to include('href="/produtos"')
    expect(html).to include("btn btn-ghost btn-sm")
    expect(html).to include("shadow-none")
    expect(html).to include("Ver")
  end

  it "supports variant, size, modifiers, disabled state and custom classes" do
    html = render_inline(
      described_class.new(
        label: "Criar",
        href: "/produtos/new",
        variant: :outline_primary,
        size: :lg,
        block: true,
        disabled: true,
        html: { class: "extra", data: { turbo_frame: "_top" } }
      )
    ).to_html

    expect(html).to include("btn btn-outline btn-primary")
    expect(html).to include("btn-lg")
    expect(html).to include("btn-block")
    expect(html).to include("extra")
    expect(html).to include('data-turbo-frame="_top"')
    expect(html).to include('aria-disabled="true"')
    expect(html).to include('tabindex="-1"')
  end

  it "raises on unknown variant or size" do
    expect { described_class.new(href: "/x", variant: :nope) }.to raise_error(KeyError)
    expect { described_class.new(href: "/x", size: :huge) }.to raise_error(KeyError)
  end
end
