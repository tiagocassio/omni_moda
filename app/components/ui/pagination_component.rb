# frozen_string_literal: true

module Ui
  class PaginationComponent < ViewComponent::Base
    def initialize(current_page:, total_pages:, url_builder: nil, html: {})
      @current_page = current_page.to_i
      @total_pages = [ total_pages.to_i, 1 ].max
      raise ArgumentError, "current_page must be positive" if @current_page.zero?

      @url_builder = url_builder || ->(page) { "#page=#{page}" }
      @html = HtmlOptions.normalize(html)
    end

    def call
      tag.nav(aria: { label: I18n.t("ui.pagination.label") }, class: @html[:class], **@html.except(:class)) do
        tag.div(class: "join") do
          safe_join([ previous_link, *page_links, next_link ])
        end
      end
    end

    private

    def previous_link
      if @current_page > 1
        link_to_page(@current_page - 1, I18n.t("ui.pagination.previous"), icon: "chevron-left")
      else
        disabled_control(I18n.t("ui.pagination.previous"), icon: "chevron-left")
      end
    end

    def next_link
      if @current_page < @total_pages
        link_to_page(@current_page + 1, I18n.t("ui.pagination.next"), icon: "chevron-right")
      else
        disabled_control(I18n.t("ui.pagination.next"), icon: "chevron-right")
      end
    end

    def page_links
      pages_to_show.map do |page|
        if page == :gap
          tag.span("…", class: "join-item btn btn-sm btn-disabled", aria: { hidden: true })
        elsif page == @current_page
          tag.span(page, class: "join-item btn btn-sm btn-active", aria: { current: "page" })
        else
          link_to(page, @url_builder.call(page), class: "join-item btn btn-sm")
        end
      end
    end

    def pages_to_show
      return (1..@total_pages).to_a if @total_pages <= 7

      pages = [ 1 ]
      pages << :gap if @current_page > 4
      pages.concat(([ @current_page - 1, 2 ].max..[ @current_page + 1, @total_pages - 1 ].min).to_a)
      pages << :gap if @current_page < @total_pages - 3
      pages << @total_pages
      pages.uniq
    end

    def link_to_page(page, label, icon:)
      link_to(@url_builder.call(page), class: "join-item btn btn-sm", aria: { label: label }) do
        safe_join([
          render(IconComponent.new(name: icon, size: :sm)),
          tag.span(label, class: "sr-only")
        ])
      end
    end

    def disabled_control(label, icon:)
      tag.span(class: "join-item btn btn-sm btn-disabled", aria: { disabled: true }) do
        safe_join([
          render(IconComponent.new(name: icon, size: :sm)),
          tag.span(label, class: "sr-only")
        ])
      end
    end
  end
end
