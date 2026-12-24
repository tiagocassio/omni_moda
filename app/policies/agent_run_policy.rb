# frozen_string_literal: true

class AgentRunPolicy < ApplicationPolicy
  def index?
    allowed?(:agent_runs, :read, tenant: Current.tenant, record: nil)
  end

  def show?
    allowed?(:agent_runs, :read, tenant: record.tenant, record: record)
  end

  def manage?
    allowed?(:agent_runs, :manage, tenant: record.tenant, record: record)
  end

  def update?
    manage?
  end

  def destroy?
    manage?
  end
end
