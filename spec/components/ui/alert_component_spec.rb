# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::AlertComponent, type: :component do
  it "renders a DaisyUI alert with the message and icon" do
    html = render_inline(described_class.new(message: "Salvo", variant: :success)).to_html

    expect(html).to include("alert-success")
    expect(html).to include('role="alert"')
    expect(html).to include("Salvo")
    expect(html).to include('data-lucide="circle-check"')
  end

  it "renders nothing when the message is blank" do
    html = render_inline(described_class.new(message: "", variant: :info)).to_html

    expect(html).to eq("")
  end

  it "supports soft, outline and dash styles and direction" do
    html = render_inline(
      described_class.new(message: "Aviso", variant: :warning, style: :outline, direction: :responsive)
    ).to_html

    expect(html).to include("alert-warning")
    expect(html).to include("alert-outline")
    expect(html).to include("alert-vertical sm:alert-horizontal")
  end

  it "raises on an unknown variant, style or direction" do
    expect { described_class.new(message: "X", variant: :nope) }.to raise_error(KeyError)
    expect { described_class.new(message: "X", style: :nope) }.to raise_error(KeyError)
    expect { described_class.new(message: "X", direction: :nope) }.to raise_error(KeyError)
  end
end
