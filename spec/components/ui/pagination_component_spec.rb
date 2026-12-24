# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ui::PaginationComponent, type: :component do
  it "renders page links, active page, previous and next controls" do
    html = render_inline(
      described_class.new(current_page: 2, total_pages: 4, url_builder: ->(page) { "/produtos?page=#{page}" })
    ).to_html

    expect(html).to include('aria-label="Paginação"')
    expect(html).to include('href="/produtos?page=1"')
    expect(html).to include('href="/produtos?page=3"')
    expect(html).to include("btn-active")
    expect(html).to include('aria-current="page"')
    expect(html).to include("Anterior")
    expect(html).to include("Próxima")
  end

  it "disables previous on the first page and next on the last page" do
    first = render_inline(
      described_class.new(current_page: 1, total_pages: 1, url_builder: ->(page) { "/p?page=#{page}" })
    ).to_html

    expect(first.scan("btn-disabled").size).to eq(2)
  end

  it "renders gaps for long pagination" do
    html = render_inline(
      described_class.new(current_page: 6, total_pages: 12, url_builder: ->(page) { "/p?page=#{page}" })
    ).to_html

    expect(html).to include("…")
    expect(html).to include('href="/p?page=1"')
    expect(html).to include('href="/p?page=12"')
  end
end
