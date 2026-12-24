# frozen_string_literal: true

module Ui
  class TextFieldComponent < ViewComponent::Base
    INPUT_TYPES = {
      text_field: "input input-sm rounded-md w-full",
      search_field: "input input-sm rounded-md w-full",
      email_field: "input input-sm rounded-md w-full",
      number_field: "input input-sm rounded-md w-full",
      password_field: "input input-sm rounded-md w-full",
      text_area: "textarea rounded-md w-full",
      file_field: "file-input rounded-md w-full"
    }.freeze

    def initialize(form:, attribute:, label:, input_type: :text_field, hint: nil,
                   required: false, input_html: {})
      @form = form
      @attribute = attribute.to_sym
      @label = label
      @input_type = input_type.to_sym
      @input_class = INPUT_TYPES.fetch(@input_type) do
        raise ArgumentError, "unknown text field input_type: #{input_type}"
      end
      @hint = hint
      @required = required
      @input_html = HtmlOptions.normalize(input_html)
    end

    def call
      tag.fieldset(class: "fieldset") do
        safe_join([
          @form.label(@attribute, @label, class: "label text-xs font-semibold uppercase tracking-wide text-accent", for: field_id),
          input,
          hint,
          errors
        ].compact)
      end
    end

    private

    def input
      options = @input_html.except(:class, :id).merge(
        id: @input_html.fetch(:id, field_id),
        class: [ @input_class, @input_html[:class] ].compact.join(" ")
      )
      options[:required] = true if @required
      @form.public_send(@input_type, @attribute, **options)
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
