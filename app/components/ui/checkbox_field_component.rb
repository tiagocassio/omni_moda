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
        class: [ "checkbox checkbox-sm", @input_html[:class] ].compact.join(" ")
      )
      tag.label(class: "label cursor-pointer justify-start gap-2", for: field_id) do
        safe_join([ @form.check_box(@attribute, **options), tag.span(@label) ])
      end
    end

    def field_id
      @form.respond_to?(:field_id) ? @form.field_id(@attribute) : "#{@form.object_name}_#{@attribute}"
    end

    def hint
      return if @hint.blank?

      tag.p(@hint, class: "label")
    end

    def errors
      messages = Array(@form.object.errors[@attribute])
      return if messages.empty?

      tag.p(messages.to_sentence, class: "text-error text-xs")
    end
  end
end
