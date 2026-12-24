# frozen_string_literal: true

module Ui
  class ButtonComponent < ViewComponent::Base
    VARIANTS = {
      primary: "btn btn-primary",
      secondary: "btn btn-secondary",
      base: "btn",
      ghost: "btn btn-ghost",
      outline: "btn btn-outline",
      neutral: "btn btn-neutral",
      success: "btn btn-success",
      warning: "btn btn-warning",
      error: "btn btn-error"
    }.freeze

    DEFAULT_SIZE_CLASS = "btn-sm"

    def initialize(label:, href: nil, variant: :primary, type: "submit", html: {})
      @label = label
      @href = href
      @variant = variant.to_sym
      @variant_class = VARIANTS.fetch(@variant)
      @type = type
      @html = HtmlOptions.normalize(html)
    end

    def call
      classes = [ @variant_class, DEFAULT_SIZE_CLASS, @html[:class] ].compact.join(" ")
      options = @html.except(:class).merge(class: classes)

      if @href.present?
        link_to @label, @href, options
      else
        tag.button @label, type: @type, **options
      end
    end
  end
end
