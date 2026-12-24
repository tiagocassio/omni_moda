# frozen_string_literal: true

class SocialPostPolicy < ApplicationPolicy
  def index?
    allowed?(:social_posts, :read, tenant: Current.tenant, record: nil)
  end

  def show?
    allowed?(:social_posts, :read, tenant: record.tenant, record: record)
  end

  def create?
    allowed?(:social_posts, :create, tenant: record.tenant || Current.tenant, record: record)
  end

  def pin_highlight?
    allowed?(:social_posts, :publish, tenant: record.tenant, record: record)
  end

  def retry_publish?
    allowed?(:social_posts, :publish, tenant: record.tenant, record: record)
  end
end
