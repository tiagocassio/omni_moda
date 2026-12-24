# frozen_string_literal: true

module Ui
  module HtmlOptions
    module_function

    def normalize(options)
      (options || {}).to_h.transform_keys(&:to_sym).deep_dup
    end
  end
end
