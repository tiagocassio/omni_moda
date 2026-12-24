# frozen_string_literal: true

FactoryBot.define do
  factory :message do
    tenant
    conversation { association :conversation, tenant: tenant }
    branch { conversation.branch }
    direction { "inbound" }
    status { "received" }
    content { "Olá, tenho interesse neste produto." }
    received_at { Time.current }
    sequence(:external_message_id) { |n| "msg-#{n}" }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant) { instance.save! }
    end

    trait :outbound do
      direction { "outbound" }
      status { "sent" }
      sender_name { "Equipe" }
      sent_at { Time.current }
    end

    trait :failed do
      direction { "outbound" }
      status { "failed" }
      error_message { "Provider failure" }
    end
  end
end
