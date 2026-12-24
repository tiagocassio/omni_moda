# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::EmptyStateComponent, type: :component do
  it "renders title, description, icon and action content" do
    html = render_inline(
      described_class.new(title: "Nenhum produto", description: "Cadastre o primeiro produto", icon: "inbox")
    ) { "Cadastrar" }.to_html

    expect(html).to include("card bg-white border border-base-300 shadow-none")
    expect(html).to include("font-display")
    expect(html).to include('data-lucide="inbox"')
    expect(html).to include("Nenhum produto")
    expect(html).to include("Cadastre o primeiro produto")
    expect(html).to include("Cadastrar")
  end

  it "omits optional content when not provided" do
    html = render_inline(described_class.new(title: "Vazio")).to_html

    expect(html).to include("Vazio")
    expect(html).not_to include("<p")
  end
end
