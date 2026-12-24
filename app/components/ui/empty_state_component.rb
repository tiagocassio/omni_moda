# frozen_string_literal: true

module Ui
  class EmptyStateComponent < ViewComponent::Base
    def initialize(title:, description: nil, icon: "inbox", html: {})
      @title = title
      @description = description
      @icon = icon
      @html = HtmlOptions.normalize(html)
    end

    def call
      tag.section(class: [ "card bg-base-100 shadow-sm", @html[:class] ].compact.join(" "), **@html.except(:class)) do
        tag.div(class: "card-body items-center py-12 text-center") do
          safe_join([
            render(IconComponent.new(name: @icon, size: :lg, html: { class: "opacity-60" })),
            tag.h2(@title, class: "mt-2 text-lg font-semibold"),
            (@description.present? ? tag.p(@description, class: "opacity-70") : nil),
            (content.present? ? tag.div(content, class: "mt-2") : nil)
          ].compact)
        end
      end
    end
  end
end
