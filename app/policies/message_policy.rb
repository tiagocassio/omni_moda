# frozen_string_literal: true

class MessagePolicy < ApplicationPolicy
  def index?
    allowed?(:conversations, :read, tenant: Current.tenant, record: nil)
  end

  def show?
    allowed?(:conversations, :read, tenant: conversation_tenant, record: record)
  end

  def create?
    allowed?(:conversations, :reply, tenant: conversation_tenant, record: record)
  end

  def reply?
    create?
  end

  def manage?
    allowed?(:conversations, :manage, tenant: conversation_tenant, record: record)
  end

  def update?
    manage?
  end

  def destroy?
    manage?
  end

  private

  def conversation_tenant
    record.conversation&.tenant || Current.tenant
  end
end
