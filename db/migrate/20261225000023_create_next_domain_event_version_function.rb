class CreateNextDomainEventVersionFunction < ActiveRecord::Migration[8.1]
  def up
    OmniModa::DomainEventVersionFunction.install(connection)
  end

  def down
    OmniModa::DomainEventVersionFunction.drop(connection)
  end
end
