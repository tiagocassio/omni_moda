# frozen_string_literal: true

require "rails_helper"

RSpec.describe OmniModa::DomainEventVersionFunction do
  let(:tenant) { create(:tenant) }

  it "installs a SECURITY DEFINER function" do
    row = ActiveRecord::Base.connection.select_one(
      "SELECT prosecdef FROM pg_proc WHERE proname = #{ActiveRecord::Base.connection.quote(described_class::NAME)}"
    )

    expect(row["prosecdef"]).to be(true)
  end

  it "returns the next version atomically per aggregate" do
    aggregate_id = SecureRandom.uuid
    other_aggregate_id = SecureRandom.uuid

    within_tenant(tenant) do
      expect(described_class.next_version(aggregate_type: "Product", aggregate_id: aggregate_id)).to eq(1)

      DomainEvent.append!(
        aggregate_type: "Product", aggregate_id: aggregate_id, event_type: OmniModa::KafkaTopics::PRODUCT_CREATED,
        payload: {}, metadata: {}, occurred_at: Time.current, version: 1
      )

      expect(described_class.next_version(aggregate_type: "Product", aggregate_id: aggregate_id)).to eq(2)
      expect(described_class.next_version(aggregate_type: "Product", aggregate_id: other_aggregate_id)).to eq(1)
    end
  end
end
