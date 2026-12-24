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

    ICONS = {
      info: "M13 16h-1v-4h-1m1-4h.01M21 12a9 9 0 11-18 0 9 9 0 0118 0z",
      success: "M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z",
      warning: "M12 9v2m0 4h.01m-6.938 4h13.856c1.54 0 2.502-1.667 1.732-3L13.732 4c-.77-1.333-2.694-1.333-3.464 0L3.34 16c-.77 1.333.192 3 1.732 3z",
      error: "M10 14l2-2m0 0l2-2m-2 2l-2-2m2 2l2 2m7-2a9 9 0 11-18 0 9 9 0 0118 0z"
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
      tag.svg(
        xmlns: "http://www.w3.org/2000/svg",
        fill: "none",
        viewBox: "0 0 24 24",
        class: "h-6 w-6 shrink-0 stroke-current",
        aria: { hidden: true }
      ) do
        tag.path(
          d: ICONS.fetch(@variant),
          "stroke-linecap" => "round",
          "stroke-linejoin" => "round",
          "stroke-width" => "2"
        )
      end
    end
  end
end
