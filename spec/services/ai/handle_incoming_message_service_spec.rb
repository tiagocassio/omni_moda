# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ai::HandleIncomingMessageService do
  it "returns an unhandled result until the AI epic implements replies" do
    result = described_class.call(conversation: nil, message: nil)

    expect(result.handled).to be(false)
    expect(result.suggestion).to be_nil
  end
end
