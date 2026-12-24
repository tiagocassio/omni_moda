# frozen_string_literal: true

FactoryBot.define do
  factory :membership do
    tenant
    user
    role { RbacSeeder.seed_system!.fetch("branch_manager") }

    trait :owner do
      role { RbacSeeder.seed_system!.fetch("tenant_owner") }
    end

    trait :tenant_owner do
      role { RbacSeeder.seed_system!.fetch("tenant_owner") }
    end

    trait :branch_manager do
      role { RbacSeeder.seed_system!.fetch("branch_manager") }
    end

    trait :sales_attendant do
      role { RbacSeeder.seed_system!.fetch("sales_attendant") }
    end

    trait :stock_operator do
      role { RbacSeeder.seed_system!.fetch("stock_operator") }
    end

    to_create do |instance|
      OmniModa::TenantContext.with(instance.tenant) do
        instance.save!
        if instance.role.scope_type == "branch" && instance.membership_branches.empty?
          headquarters = instance.tenant.headquarters_branch
          MembershipBranch.create!(tenant: instance.tenant, membership: instance, branch: headquarters) if headquarters
        end
      end
    end
  end
end
