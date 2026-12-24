# frozen_string_literal: true

class Ui::PaginationComponentPreview < ViewComponent::Preview
  def default
    render Ui::PaginationComponent.new(
      current_page: 2,
      total_pages: 5,
      url_builder: ->(page) { "?page=#{page}" }
    )
  end

  def boundaries
    render Ui::PaginationComponent.new(
      current_page: 1,
      total_pages: 3,
      url_builder: ->(page) { "?page=#{page}" }
    )
  end

  def many_pages
    render Ui::PaginationComponent.new(
      current_page: 6,
      total_pages: 12,
      url_builder: ->(page) { "?page=#{page}" }
    )
  end
end
