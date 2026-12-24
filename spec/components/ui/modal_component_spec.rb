# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::ModalComponent, type: :component do
  it "renders a dialog with title, content, close control and actions" do
    component = described_class.new(title: "Confirmar", id: "confirm-modal", size: :sm, open: true, actions: "Ações")
    html = render_inline(component) { "Conteúdo" }.to_html

    expect(html).to include("<dialog")
    expect(html).to include('id="confirm-modal"')
    expect(html).to include("modal modal-bottom sm:modal-middle modal-open")
    expect(html).to include("max-w-sm")
    expect(html).to include("Confirmar")
    expect(html).to include("Conteúdo")
    expect(html).to include("Ações")
    expect(html).to include("modal-action")
    expect(html).to include("bg-white shadow-none")
    expect(html).to include("font-display")
    expect(html).to include("Fechar")
  end

  it "renders a closed dialog without the open attribute" do
    html = render_inline(described_class.new(title: "Fechado")).to_html

    expect(html).not_to include("modal-open")
    expect(html).not_to include(" open=\"open\"")
  end

  it "raises on unknown size" do
    expect { described_class.new(size: :giant) }.to raise_error(ArgumentError)
  end
end
