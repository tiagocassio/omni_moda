# frozen_string_literal: true

FactoryBot.define do
  factory :permission_action do
    permission
    action { "read" }
  end
end
