# frozen_string_literal: true

module Ui
  class IconComponent < ViewComponent::Base
    SIZES = {
      xs: "h-3 w-3",
      sm: "h-4 w-4",
      md: "h-5 w-5",
      lg: "h-6 w-6",
      xl: "h-8 w-8"
    }.freeze

    def initialize(name:, size: :md, label: nil, html: {})
      @name = name.to_s
      raise ArgumentError, "icon name is required" if @name.blank?

      @size_class = SIZES.fetch(size.to_sym) do
        raise ArgumentError, "unknown icon size: #{size}"
      end
      @label = label
      @html = HtmlOptions.normalize(html)
    end

    def call
      classes = [ @size_class, "shrink-0", @html[:class] ].compact.join(" ")
      aria = @html[:aria] || (@label.present? ? { role: "img", label: @label } : { hidden: true })
      options = @html.except(:class, :aria).merge(class: classes, "data-lucide" => @name, aria: aria)
      tag.i("", **options)
    end
  end
end
