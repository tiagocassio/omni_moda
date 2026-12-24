# frozen_string_literal: true

module Ui
  class PageHeaderComponent < ViewComponent::Base
    def initialize(title:, subtitle: nil, html: {})
      @title = title
      @subtitle = subtitle
      @html = HtmlOptions.normalize(html)
    end

    def call
      classes = [ "flex flex-wrap items-end justify-between gap-3", @html[:class] ].compact.join(" ")
      tag.header(class: classes, **@html.except(:class)) do
        safe_join([ heading, actions ].compact)
      end
    end

    private

    def heading
      parts = [ tag.h1(@title, class: "text-3xl font-semibold tracking-tight") ]
      parts << tag.p(@subtitle, class: "mt-1 opacity-70") if @subtitle.present?
      tag.div { safe_join(parts) }
    end

    def actions
      return if content.blank?

      tag.div(content, class: "flex flex-wrap items-center gap-2")
    end
  end
end
