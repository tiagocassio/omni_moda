# frozen_string_literal: true

module Ui
  class SelectFieldComponent < ViewComponent::Base
    def initialize(form:, attribute:, label:, choices:, include_blank: nil,
                   select_options: {}, hint: nil, required: false, input_html: {})
      @form = form
      @attribute = attribute.to_sym
      @label = label
      @choices = choices.map { |choice| choice.is_a?(Array) ? choice : [ choice, choice ] }
      @include_blank = include_blank
      @select_options = HtmlOptions.normalize(select_options)
      @hint = hint
      @required = required
      @input_html = HtmlOptions.normalize(input_html)
    end

    def call
      tag.fieldset(class: "fieldset") do
        safe_join([
          @form.label(@attribute, @label, class: "label text-xs font-semibold uppercase tracking-wide text-accent", for: field_id),
          select,
          hint,
          errors
        ].compact)
      end
    end

    private

    def select
      options = @select_options.merge(include_blank: @include_blank) unless @include_blank.nil?
      options ||= @select_options
      html = @input_html.except(:class, :id, :selected).merge(
        id: @input_html.fetch(:id, field_id),
        class: [ "select select-sm rounded-md w-full", @input_html[:class] ].compact.join(" ")
      )
      html[:required] = true if @required
      selected = @input_html.fetch(:selected) { current_value }
      @form.select(@attribute, options_for_select(@choices, selected), options, **html)
    end

    def current_value
      @form.object.public_send(@attribute) if @form.object.respond_to?(@attribute)
    end

    def field_id
      return @form.field_id(@attribute) if @form.respond_to?(:field_id)

      base = @form.object_name.presence
      base ? "#{base}_#{@attribute}" : @attribute.to_s
    end

    def hint
      return if @hint.blank?

      tag.p(@hint, class: "label text-xs text-accent")
    end

    def errors
      messages = Array(@form.object.errors[@attribute]) if @form.object.respond_to?(:errors)
      return if messages.blank?

      tag.p(messages.to_sentence, class: "text-error text-xs")
    end
  end
end
