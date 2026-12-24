# frozen_string_literal: true

module Ui
  class CardComponent < ViewComponent::Base
    VARIANTS = {
      plain: nil,
      bordered: "card-border",
      dashed: "card-dash"
    }.freeze

    SIZES = {
      xs: "card-xs",
      sm: "card-sm",
      md: "card-md",
      lg: "card-lg",
      xl: "card-xl"
    }.freeze

    PADDINGS = {
      normal: "card-body gap-4",
      compact: "card-body gap-3 p-4"
    }.freeze

    def initialize(title: nil, subtitle: nil, padding: :normal, variant: :plain, size: nil, html: {})
      @title = title
      @subtitle = subtitle
      @padding = padding.to_sym
      @padding_class = PADDINGS.fetch(@padding) do
        raise ArgumentError, "unknown padding: #{@padding}"
      end
      @variant_class = VARIANTS.fetch(variant.to_sym)
      @size_class = SIZES.fetch(size.to_sym) if size
      @html = HtmlOptions.normalize(html)
    end

    def call
      classes = [ "card", "bg-white", "border border-base-300 shadow-none",
                  @variant_class, @size_class, @html[:class] ].compact.join(" ")

      tag.section(class: classes, **@html.except(:class)) do
        tag.div(class: @padding_class) do
          safe_join([ header, content ].compact)
        end
      end
    end

    private

    def header
      return if @title.blank? && @subtitle.blank?

      parts = []
      parts << tag.h2(@title, class: "card-title font-display text-xl tracking-tight") if @title.present?
      parts << tag.p(@subtitle, class: "text-sm text-accent") if @subtitle.present?
      tag.header { safe_join(parts) }
    end
  end
end
