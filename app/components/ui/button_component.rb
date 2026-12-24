# frozen_string_literal: true

module Ui
  class ButtonComponent < ViewComponent::Base
    VARIANTS = {
      base: "btn",
      primary: "btn btn-primary",
      secondary: "btn btn-secondary",
      accent: "btn btn-accent",
      neutral: "btn btn-neutral",
      info: "btn btn-info",
      success: "btn btn-success",
      warning: "btn btn-warning",
      error: "btn btn-error",
      outline: "btn btn-outline border-base-300 bg-white text-base-content",
      dash: "btn btn-dash",
      soft: "btn btn-soft",
      ghost: "btn btn-ghost",
      link: "btn btn-link",
      outline_primary: "btn btn-outline btn-primary",
      outline_error: "btn btn-outline btn-error",
      soft_primary: "btn btn-soft btn-primary",
      soft_success: "btn btn-soft btn-success",
      soft_error: "btn btn-soft btn-error"
    }.freeze

    SIZES = {
      xs: "btn-xs",
      sm: "btn-sm",
      md: "btn-md",
      lg: "btn-lg",
      xl: "btn-xl"
    }.freeze

    MODIFIERS = {
      block: "btn-block",
      wide: "btn-wide",
      square: "btn-square",
      circle: "btn-circle"
    }.freeze

    def initialize(label: nil, href: nil, variant: :primary, size: :sm, type: "submit",
                   loading: false, disabled: false, block: false, wide: false,
                   square: false, circle: false, icon: nil, html: {})
      @label = label
      @href = href
      @icon = icon
      @variant_class = VARIANTS.fetch(variant.to_sym)
      @size_class = SIZES.fetch(size.to_sym)
      @type = type
      @loading = loading
      @disabled = disabled
      @modifier_classes = []
      @modifier_classes << MODIFIERS[:block] if block
      @modifier_classes << MODIFIERS[:wide] if wide
      @modifier_classes << MODIFIERS[:square] if square
      @modifier_classes << MODIFIERS[:circle] if circle
      @html = HtmlOptions.normalize(html)
    end

    def call
      classes = [ @variant_class, @size_class, "shadow-none", *@modifier_classes, @html[:class] ].compact.join(" ")
      options = @html.except(:class).merge(class: classes)

      if @href.present?
        if @disabled
          options = options.merge(aria: options.fetch(:aria, {}).merge(disabled: true), tabindex: -1)
        end
        link_to button_content, @href, options
      else
        options = options.merge(disabled: true) if @disabled
        options = options.merge(aria: options.fetch(:aria, {}).merge(busy: true)) if @loading
        tag.button button_content, type: @type, **options
      end
    end

    private

    def button_content
      parts = []
      parts << render(IconComponent.new(name: @icon, size: :sm)) if @icon.present?
      parts << (@label || content)
      return safe_join(parts) unless @loading

      safe_join([ tag.span(class: "loading loading-spinner"), *parts ])
    end
  end
end
