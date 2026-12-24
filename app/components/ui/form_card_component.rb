# frozen_string_literal: true

module Ui
  class FormCardComponent < ViewComponent::Base
    VARIANTS = {
      plain: nil,
      bordered: "card-border"
    }.freeze

    PADDINGS = {
      normal: "card-body gap-4",
      compact: "card-body gap-3 p-4"
    }.freeze

    def initialize(title: nil, subtitle: nil, variant: :plain, padding: :normal, html: {})
      @title = title
      @subtitle = subtitle
      @variant_class = VARIANTS.fetch(variant.to_sym)
      @padding_class = PADDINGS.fetch(padding.to_sym)
      @html = HtmlOptions.normalize(html)
    end

    def call
      classes = [ "card", "bg-base-100", ("shadow-sm" unless @variant_class),
                  @variant_class, @html[:class] ].compact.join(" ")
      tag.section(class: classes, **@html.except(:class)) do
        tag.div(class: @padding_class) { safe_join([ header, content ].compact) }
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
