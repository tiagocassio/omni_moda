# frozen_string_literal: true

require "rails_helper"

RSpec.describe DomainEvent, type: :model do
  let(:tenant) { create(:tenant) }

  it "validates required attributes" do
    event = described_class.new

    expect(event).not_to be_valid
    expect(event.errors.attribute_names).to include(:aggregate_type, :aggregate_id, :event_type, :occurred_at, :version)
  end

  it "is append-only once persisted" do
    aggregate_id = SecureRandom.uuid
    event = within_tenant(tenant) do
      described_class.append!(
        aggregate_type: "Product",
        aggregate_id: aggregate_id,
        event_type: OmniModa::KafkaTopics::PRODUCT_CREATED,
        payload: { product_id: aggregate_id },
        occurred_at: Time.current,
        version: 1
      )
    end

    expect(event).to be_readonly
    expect { within_tenant(tenant) { event.update!(payload: {}) } }
      .to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { within_tenant(tenant) { event.destroy! } }
      .to raise_error(ActiveRecord::ReadOnlyRecord)
  end

  it "requires a tenant context" do
    expect do
      described_class.append!(
        aggregate_type: "Product",
        aggregate_id: SecureRandom.uuid,
        event_type: OmniModa::KafkaTopics::PRODUCT_CREATED,
        payload: {},
        occurred_at: Time.current,
        version: 1
      )
    end.to raise_error(OmniModa::Errors::MissingTenantScope)
  end
end
