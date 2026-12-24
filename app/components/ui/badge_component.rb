# frozen_string_literal: true

module Ui
  class BadgeComponent < ViewComponent::Base
    COLORS = {
      neutral: "badge-soft badge-neutral",
      primary: "badge-soft badge-primary",
      secondary: "badge-soft badge-secondary",
      accent: "badge-soft badge-accent",
      info: "badge-soft badge-info",
      success: "badge-soft badge-success",
      warning: "badge-soft badge-warning",
      error: "badge-soft badge-error"
    }.freeze

    STYLES = {
      outline: "badge-outline",
      dash: "badge-dash",
      soft: "badge-soft",
      ghost: "badge-ghost"
    }.freeze

    VARIANTS = COLORS.merge(STYLES).freeze

    SIZES = {
      xs: "badge-xs",
      sm: "badge-sm",
      md: "badge-md",
      lg: "badge-lg",
      xl: "badge-xl"
    }.freeze

    def initialize(text: nil, variant: :neutral, style: nil, size: :sm, html: {})
      @text = text
      @variant = variant.to_sym
      @variant_class = VARIANTS.fetch(@variant)
      @style = style&.to_sym
      @style_class = @style ? STYLES.fetch(@style) : nil
      @size_class = SIZES.fetch(size.to_sym) do
        raise ArgumentError, "unknown badge size: #{size}"
      end
      @html = HtmlOptions.normalize(html)
    end

    def call
      classes = [ "badge", @size_class, "rounded-sm font-medium", @variant_class, @style_class,
                  @html[:class] ].compact.join(" ").split.uniq.join(" ")
      body = @text.presence || content
      tag.span(body, class: classes, **@html.except(:class))
    end
  end
end
