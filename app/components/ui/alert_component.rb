# frozen_string_literal: true

module Ui
  class AlertComponent < ViewComponent::Base
    VARIANTS = {
      info: "alert alert-info",
      success: "alert alert-success",
      warning: "alert alert-warning",
      error: "alert alert-error"
    }.freeze

    def initialize(message: nil, variant: :info, spaced: true, html: {})
      @message = message
      @variant = variant.to_sym
      @variant_class = VARIANTS.fetch(@variant)
      @spaced = spaced
      @html = HtmlOptions.normalize(html)
    end

    def call
      body = @message.presence || content
      return if body.blank?

      classes = [ @variant_class, ("mb-4" if @spaced), @html[:class] ].compact.join(" ")
      tag.div(class: classes, role: "alert", **@html.except(:class)) do
        tag.span(body)
      end
    end
  end
end
