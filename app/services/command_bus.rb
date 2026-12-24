# frozen_string_literal: true

# Entry point for every domain write. Controllers, jobs and APIs dispatch
# command classes through this bus instead of mutating models directly.
class CommandBus
  def self.dispatch(command_class, **kwargs)
    command_class.call(**kwargs)
  end
end
