# frozen_string_literal: true

require "rails_helper"

RSpec.describe OmniModa::KafkaTopics do
  it "uses hyphen-separated ASCII topic names" do
    described_class::ALL.each do |topic|
      expect(topic).to match(/\A[a-z0-9]+(-[a-z0-9]+)*\z/)
      expect(topic).not_to include(".", "_")
    end
  end

  it "uses the event type as the Kafka topic" do
    described_class::ALL.each do |name|
      expect(described_class.topic_for(name)).to eq(name)
    end
  end

  it "keeps explicit mapped, routed and publish-only allowlists" do
    expect(described_class::EVENT_TO_TOPIC.keys).to match_array(described_class::ALL)
    expect(described_class::ROUTED & described_class::PUBLISH_ONLY).to be_empty
    expect(described_class::ROUTED | described_class::PUBLISH_ONLY).to match_array(described_class::ALL)
    expect(described_class::PUBLISH_ONLY).to include(
      OmniModa::KafkaTopics::BRANCH_CREATED,
      OmniModa::KafkaTopics::BRANCH_UPDATED,
      OmniModa::KafkaTopics::MEMBERSHIP_ROLE_ASSIGNED
    )
  end

  it "fails fast for unmapped event types" do
    expect { described_class.topic_for("not-mapped") }.to raise_error(OmniModa::Errors::UnknownEventType)
  end
end
