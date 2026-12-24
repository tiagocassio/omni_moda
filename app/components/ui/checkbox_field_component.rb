# frozen_string_literal: true

module Ui
  class CheckboxFieldComponent < ViewComponent::Base
    def initialize(form:, attribute:, label:, hint: nil, input_html: {})
      @form = form
      @attribute = attribute.to_sym
      @label = label
      @hint = hint
      @input_html = HtmlOptions.normalize(input_html)
    end

    def call
      tag.fieldset(class: "fieldset") do
        safe_join([ checkbox_label, hint, errors ].compact)
      end
    end

    private

    def checkbox_label
      options = @input_html.except(:class, :id).merge(
        id: @input_html.fetch(:id, field_id),
        class: [ "checkbox checkbox-sm rounded-sm", @input_html[:class] ].compact.join(" ")
      )
      tag.label(class: "label cursor-pointer justify-start gap-2 text-sm", for: field_id) do
        safe_join([ @form.check_box(@attribute, **options), tag.span(@label) ])
      end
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
