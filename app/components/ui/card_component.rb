# frozen_string_literal: true

module Ui
  class CardComponent < ViewComponent::Base
    def initialize(title: nil, subtitle: nil, padding: :normal, html: {})
      @title = title
      @subtitle = subtitle
      @padding = padding.to_sym
      raise ArgumentError, "unknown padding: #{@padding}" unless %i[normal compact].include?(@padding)

      @html = HtmlOptions.normalize(html)
    end

    def call
      classes = [ "card bg-base-100 shadow-sm", @html[:class] ].compact.join(" ")
      body_classes = @padding == :compact ? "card-body gap-3 p-4" : "card-body gap-4"

      tag.section(class: classes, **@html.except(:class)) do
        tag.div(class: body_classes) do
          safe_join([ header, content ].compact)
        end
      end
    end

    private

    def header
      return if @title.blank? && @subtitle.blank?

      parts = []
      parts << tag.h2(@title, class: "card-title text-xl") if @title.present?
      parts << tag.p(@subtitle, class: "text-sm opacity-70") if @subtitle.present?
      tag.header { safe_join(parts) }
    end
  end
end
