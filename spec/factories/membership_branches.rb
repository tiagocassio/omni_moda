# frozen_string_literal: true

FactoryBot.define do
  factory :membership_branch do
    tenant
    membership { association :membership, tenant: tenant }
    branch { association :branch, tenant: tenant }

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant) { instance.save! }
    end
  end
end
