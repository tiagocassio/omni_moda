# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::AlertComponent, type: :component do
  it "renders a DaisyUI alert with the message" do
    html = render_inline(described_class.new(message: "Salvo", variant: :success)).to_html

    expect(html).to include("alert-success")
    expect(html).to include('role="alert"')
    expect(html).to include("Salvo")
  end

  it "renders nothing when the message is blank" do
    html = render_inline(described_class.new(message: "", variant: :info)).to_html

    expect(html).to eq("")
  end

  it "raises on an unknown variant" do
    expect { described_class.new(message: "X", variant: :nope) }.to raise_error(KeyError)
  end
end
