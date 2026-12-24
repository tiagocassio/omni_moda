# frozen_string_literal: true

class DomainEvent < ApplicationRecord
  include TenantScoped

  validates :aggregate_type, :aggregate_id, :event_type, :occurred_at, :version, presence: true

  before_destroy { raise ActiveRecord::ReadOnlyRecord, "DomainEvent records are append-only" }
  before_update { raise ActiveRecord::ReadOnlyRecord, "DomainEvent records are append-only" }

  class << self
    def append!(attributes)
      tenant = OmniModa::TenantContext.current_or_raise!

      create!(
        attributes.merge(
          tenant_id: attributes.fetch(:tenant_id, tenant.tenant_id)
        )
      )
    end
  end

  def readonly?
    persisted?
  end

  def branch_id
    metadata["branch_id"] || metadata[:branch_id]
  end
end
