# frozen_string_literal: true

# Entry point for read models and projections. Heavy reads and list queries go
# through here so they can be tested and cached independently of controllers.
class QueryBus
  def self.ask(query_class, **kwargs)
    query_class.call(**kwargs)
  end
end
