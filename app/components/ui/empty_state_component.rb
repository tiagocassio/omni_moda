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
      tag.section(class: [ "card bg-white border border-base-300 shadow-none", @html[:class] ].compact.join(" "), **@html.except(:class)) do
        tag.div(class: "card-body items-center py-12 text-center") do
          safe_join([
            render(IconComponent.new(name: @icon, size: :lg, html: { class: "text-accent" })),
            tag.h2(@title, class: "mt-2 font-display text-xl font-semibold tracking-tight"),
            (@description.present? ? tag.p(@description, class: "text-sm text-accent") : nil),
            (content.present? ? tag.div(content, class: "mt-2") : nil)
          ].compact)
        end
      end
    end
  end
end
