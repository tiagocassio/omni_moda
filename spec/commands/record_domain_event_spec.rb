# frozen_string_literal: true

require "rails_helper"

RSpec.describe RecordDomainEvent do
  let(:tenant) { create(:tenant) }

  it "appends a versioned domain event and outbox message inside the tenant transaction" do
    aggregate_id = SecureRandom.uuid
    event = within_tenant(tenant) do
      CommandBus.dispatch(
        described_class,
        event_type: OmniModa::KafkaTopics::PRODUCT_CREATED,
        aggregate_type: "Product",
        aggregate_id: aggregate_id,
        payload: { product_id: aggregate_id, name: "Dress" }
      )
    end

    within_tenant(tenant) do
      expect(DomainEvent.where(event_type: OmniModa::KafkaTopics::PRODUCT_CREATED).count).to eq(1)
      expect(event.tenant_id).to eq(tenant.id)
      expect(event.version).to eq(1)
      expect(event.payload).to include("product_id" => aggregate_id, "name" => "Dress")

      outbox = OutboxMessage.find_by!(domain_event_id: event.id)
      expect(outbox.status).to eq("pending")
      expect(outbox.topic).to eq(OmniModa::KafkaTopics::PRODUCT_CREATED)
      expect(outbox.payload).to include(
        "event_id" => event.id,
        "tenant_id" => tenant.id,
        "event_type" => OmniModa::KafkaTopics::PRODUCT_CREATED
      )
    end
  end

  it "increments the aggregate version per event" do
    aggregate_id = SecureRandom.uuid

    within_tenant(tenant) do
      2.times do
        CommandBus.dispatch(
          described_class,
          event_type: OmniModa::KafkaTopics::PRODUCT_UPDATED,
          aggregate_type: "Product",
          aggregate_id: aggregate_id,
          payload: { product_id: aggregate_id }
        )
      end

      expect(DomainEvent.where(aggregate_type: "Product", aggregate_id: aggregate_id).pluck(:version)).to eq([ 1, 2 ])
    end
  end

  it "fails closed without a tenant context" do
    expect do
      described_class.call(
        event_type: OmniModa::KafkaTopics::PRODUCT_CREATED,
        aggregate_type: "Product",
        aggregate_id: SecureRandom.uuid,
        payload: {}
      )
    end.to raise_error(OmniModa::Errors::MissingTenantScope)
  end
end
