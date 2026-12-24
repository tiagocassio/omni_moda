# frozen_string_literal: true

class ConversationPolicy < ApplicationPolicy
  def index?
    allowed?(:conversations, :read, tenant: Current.tenant, record: nil)
  end

  def show?
    allowed?(:conversations, :read, tenant: record.tenant, record: record)
  end

  def reply?
    allowed?(:conversations, :reply, tenant: record.tenant, record: record)
  end

  def manage?
    allowed?(:conversations, :manage, tenant: record.tenant, record: record)
  end
end
