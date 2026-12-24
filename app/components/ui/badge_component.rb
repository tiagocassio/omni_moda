# frozen_string_literal: true

module Ui
  class BadgeComponent < ViewComponent::Base
    VARIANTS = {
      neutral: "badge-neutral",
      primary: "badge-primary",
      secondary: "badge-secondary",
      info: "badge-info",
      success: "badge-success",
      warning: "badge-warning",
      error: "badge-error",
      outline: "badge-outline",
      ghost: "badge-ghost"
    }.freeze

    SIZES = %i[xs sm md lg].freeze

    def initialize(text: nil, variant: :neutral, size: :sm, html: {})
      @text = text
      @variant = variant.to_sym
      @variant_class = VARIANTS.fetch(@variant)
      @size = size.to_sym
      raise ArgumentError, "unknown badge size: #{@size}" unless SIZES.include?(@size)

      @html = HtmlOptions.normalize(html)
    end

    def call
      classes = [ "badge", "badge-#{@size}", @variant_class, @html[:class] ].compact.join(" ")
      body = @text.presence || content
      tag.span(body, class: classes, **@html.except(:class))
    end
  end
end
