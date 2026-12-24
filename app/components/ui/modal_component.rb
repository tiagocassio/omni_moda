# frozen_string_literal: true

module Ui
  class ModalComponent < ViewComponent::Base
    SIZES = {
      sm: "max-w-sm",
      md: "max-w-xl",
      lg: "max-w-3xl",
      xl: "max-w-5xl"
    }.freeze

    def initialize(title: nil, id: nil, size: :lg, open: false, actions: nil, html: {})
      @title = title
      @id = id.presence || "modal-#{SecureRandom.hex(4)}"
      @size_class = SIZES.fetch(size.to_sym) do
        raise ArgumentError, "unknown modal size: #{size}"
      end
      @open = open
      @actions = actions
      @html = HtmlOptions.normalize(html)
    end

    def call
      classes = [ "modal modal-bottom sm:modal-middle", ("modal-open" if @open), @html[:class] ].compact.join(" ")
      dialog_options = @html.except(:class).merge(id: @id, class: classes)
      dialog_options[:open] = true if @open
      tag.dialog(**dialog_options) do
        safe_join([ modal_box ])
      end
    end

    private

    def modal_box
      tag.div(class: "modal-box w-11/12 #{@size_class} border border-base-300 bg-white shadow-none") do
        safe_join([ close_button, heading, body, actions ].compact)
      end
    end

    def actions
      return if @actions.blank?

      tag.div(@actions, class: "modal-action")
    end

    def close_button
      tag.div(class: "modal-action absolute right-2 top-2 mt-0") do
        tag.form(method: "dialog") do
          tag.button(
            render(IconComponent.new(name: "x", size: :sm, label: I18n.t("ui.modal.close"))),
            type: "submit",
            class: "btn btn-sm btn-circle btn-ghost",
            aria: { label: I18n.t("ui.modal.close") }
          )
        end
      end
    end

    def heading
      return if @title.blank?

      tag.h3(@title, class: "font-display text-lg font-semibold tracking-tight")
    end

    def body
      tag.div(content, class: "py-4")
    end
  end
end
