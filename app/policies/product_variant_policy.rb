class ProductVariantPolicy < ApplicationPolicy
  def adjust_stock?
    member_of?(record.tenant)
  end

  def update?
    member_of?(record.tenant)
  end
end
