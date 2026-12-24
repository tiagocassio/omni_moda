# frozen_string_literal: true

module Ui
  class AlertComponent < ViewComponent::Base
    VARIANTS = {
      info: "alert alert-info",
      success: "alert alert-success",
      warning: "alert alert-warning",
      error: "alert alert-error"
    }.freeze

    STYLES = {
      solid: nil,
      soft: "alert-soft",
      outline: "alert-outline",
      dash: "alert-dash"
    }.freeze

    DIRECTIONS = {
      horizontal: "alert-horizontal",
      vertical: "alert-vertical",
      responsive: "alert-vertical sm:alert-horizontal"
    }.freeze

    ICON_NAMES = {
      info: "info",
      success: "circle-check",
      warning: "triangle-alert",
      error: "circle-x"
    }.freeze

    def initialize(message: nil, title: nil, variant: :info, style: :solid, direction: nil, spaced: true,
                   html: {})
      @message = message
      @title = title
      @variant = variant.to_sym
      @variant_class = VARIANTS.fetch(@variant)
      @style_class = STYLES.fetch(style.to_sym)
      @direction_class = DIRECTIONS.fetch(direction.to_sym) if direction
      @spaced = spaced
      @html = HtmlOptions.normalize(html)
    end

    def call
      body = @message.presence || content
      return if body.blank? && @title.blank?

      classes = [ @variant_class, "w-full", @style_class, @direction_class,
                  ("mb-4" if @spaced), @html[:class] ].compact.join(" ")
      tag.div(class: classes, role: "alert", **@html.except(:class)) do
        safe_join([ icon, body_content(body) ])
      end
    end

    private

    def body_content(body)
      return tag.span(body) if @title.blank?

      description = tag.div(body, class: "text-xs") if body.present?
      tag.div(safe_join([ tag.h3(@title, class: "font-bold"), description ].compact))
    end

    def icon
      tag.i(
        "",
        class: "h-6 w-6 shrink-0",
        "data-lucide" => ICON_NAMES.fetch(@variant),
        aria: { hidden: true }
      )
    end
  end
end
