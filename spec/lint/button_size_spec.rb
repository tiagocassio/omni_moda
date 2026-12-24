# frozen_string_literal: true

require "rails_helper"

# Every button in the app has one height: `btn-sm` (Ui::ButtonComponent applies it).
# Hand-written `btn` markup must carry `btn-sm` too, otherwise it renders taller than
# the buttons beside it. Square and circle icon buttons of the app chrome are the
# only exception.
RSpec.describe "Button size standard" do
  TEMPLATE_GLOBS = %w[app/views/**/*.erb app/components/**/*.erb].freeze
  CLASS_ATTRIBUTE = /class="([^"]*)"/
  SIZED = /\bbtn-(sm|xs)\b/
  ICON_ONLY = /\bbtn-(square|circle)\b/

  it "gives every hand-written btn the standard btn-sm size" do
    offenders = TEMPLATE_GLOBS.flat_map { |glob| Dir[Rails.root.join(glob)] }.flat_map do |path|
      File.readlines(path).each_with_index.flat_map do |line, index|
        line.scan(CLASS_ATTRIBUTE).flatten.filter_map do |classes|
          next if classes.include?("<%")
          next unless classes.split.include?("btn")
          next if classes.match?(SIZED) || classes.match?(ICON_ONLY)

          "#{Pathname(path).relative_path_from(Rails.root)}:#{index + 1} class=\"#{classes}\""
        end
      end
    end

    expect(offenders).to be_empty, "Buttons outside the btn-sm standard:\n#{offenders.join("\n")}"
  end
end
