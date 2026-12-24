# frozen_string_literal: true

module Ui
  class PageHeaderComponent < ViewComponent::Base
    def initialize(title:, subtitle: nil, html: {})
      @title = title
      @subtitle = subtitle
      @html = HtmlOptions.normalize(html)
    end

    def call
      classes = [ "flex flex-wrap items-end justify-between gap-3 border-b border-base-300 pb-4",
                  @html[:class] ].compact.join(" ")
      tag.header(class: classes, **@html.except(:class)) do
        safe_join([ heading, actions ].compact)
      end
    end

    private

    def heading
      parts = [ tag.h1(@title, class: "font-display text-3xl font-semibold tracking-tight") ]
      parts << tag.p(@subtitle, class: "mt-1 text-sm text-accent") if @subtitle.present?
      tag.div { safe_join(parts) }
    end

    def actions
      return if content.blank?

      tag.div(content, class: "ml-auto flex flex-wrap items-center justify-end gap-2")
    end
  end
end
