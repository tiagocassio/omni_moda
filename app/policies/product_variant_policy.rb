# frozen_string_literal: true

class ProductVariantPolicy < ApplicationPolicy
  def adjust_stock?
    allowed?(:inventory, :adjust_stock, tenant: record.tenant, record: record)
  end

  def update?
    allowed?(:inventory, :update, tenant: record.tenant, record: record)
  end
end
