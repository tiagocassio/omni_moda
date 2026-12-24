# frozen_string_literal: true

module OmniModa
  module PgUniqueConstraint
    module_function

    # The violated constraint name comes from the Postgres diagnostic field;
    # the error message is the fallback when no result is attached.
    def match?(error, constraint_name)
      cause = error.cause
      if defined?(PG) && cause.is_a?(PG::UniqueViolation)
        name = cause.result&.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME)
        return name == constraint_name if name
      end

      error.message.include?(constraint_name)
    end
  end
end
