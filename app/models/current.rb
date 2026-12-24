class Current < ActiveSupport::CurrentAttributes
  attribute :tenant, :branch, :user, :membership
end
