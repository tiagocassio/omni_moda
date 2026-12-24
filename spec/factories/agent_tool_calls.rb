# frozen_string_literal: true

FactoryBot.define do
  factory :agent_tool_call do
    agent_run
    tenant { agent_run.tenant }
    branch { agent_run.branch }
    tool_name { "lookup_product_by_sku" }
    arguments_json { { "sku" => "VEST-001" } }
    result_json { { "found" => true, "available_stock" => 3 } }
    duration_milliseconds { 12 }
    status { "ok" }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant) { instance.save! }
    end

    trait :error do
      status { "error" }
      result_json { { "error" => "Tool failed" } }
    end
  end
end
