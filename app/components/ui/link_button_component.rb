# frozen_string_literal: true

module Ui
  class LinkButtonComponent < ViewComponent::Base
    VARIANTS = ButtonComponent::VARIANTS
    SIZES = ButtonComponent::SIZES
    MODIFIERS = ButtonComponent::MODIFIERS

    def initialize(label: nil, href: "#", variant: :ghost, size: :sm,
                   block: false, wide: false, disabled: false, html: {})
      @label = label
      @href = href
      @variant_class = VARIANTS.fetch(variant.to_sym)
      @size_class = SIZES.fetch(size.to_sym)
      @modifier_classes = []
      @modifier_classes << MODIFIERS[:block] if block
      @modifier_classes << MODIFIERS[:wide] if wide
      @disabled = disabled
      @html = HtmlOptions.normalize(html)
    end

    def call
      classes = [ @variant_class, @size_class, *@modifier_classes, @html[:class] ].compact.join(" ")
      options = @html.except(:class).merge(class: classes)
      if @disabled
        options = options.merge(aria: options.fetch(:aria, {}).merge(disabled: true), tabindex: -1)
      end
      link_to(@label.presence || content, @href, options)
    end
  end
end
