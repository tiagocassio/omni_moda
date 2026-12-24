# frozen_string_literal: true

FactoryBot.define do
  factory :agent_run do
    tenant
    branch { association :branch, tenant: tenant }
    conversation { association :conversation, tenant: tenant, branch: branch }
    inbound_message { nil }
    status { "completed" }
    model_name { "stub" }
    prompt_tokens { 12 }
    completion_tokens { 24 }
    tool_calls_count { 0 }
    latency_milliseconds { 120 }
    response_text { "Resposta do agente" }
    metadata { {} }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant) { instance.save! }
    end

    trait :running do
      status { "running" }
    end

    trait :handoff do
      status { "handoff" }
    end

    trait :failed do
      status { "failed" }
      error_message { "Agent failure" }
    end
  end
end
