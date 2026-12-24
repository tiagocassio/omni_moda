# frozen_string_literal: true

module OmniModa
  # Atomic next aggregate version using an advisory transaction lock.
  #
  # SECURITY DEFINER keeps the function stable if the caller runs under a
  # narrower database role; domain_events itself remains tenant-scoped by RLS,
  # so the current tenant GUC is still applied for normal callers.
  module DomainEventVersionFunction
    NAME = "next_domain_event_version"
    VERSION = 1
    APP_ROLE = ENV.fetch("DB_USERNAME", "omni_moda_app")

    module_function

    def install(connection)
      connection.execute <<~SQL
        CREATE OR REPLACE FUNCTION #{NAME}(p_aggregate_type text, p_aggregate_id bigint)
        RETURNS bigint
        LANGUAGE plpgsql
        VOLATILE
        SECURITY DEFINER
        SET search_path = public
        AS $$
        BEGIN
          PERFORM pg_advisory_xact_lock(
            hashtextextended(p_aggregate_type || ':' || p_aggregate_id::text, 0)
          );
          RETURN COALESCE(
            (SELECT max(version) FROM domain_events
              WHERE aggregate_type = p_aggregate_type AND aggregate_id = p_aggregate_id),
            0
          ) + 1;
        END
        $$
      SQL
      connection.execute "REVOKE ALL ON FUNCTION #{NAME}(text, bigint) FROM PUBLIC"
      connection.execute <<~SQL
        DO $$
        BEGIN
          IF EXISTS (SELECT FROM pg_roles WHERE rolname = '#{APP_ROLE}') THEN
            GRANT EXECUTE ON FUNCTION #{NAME}(text, bigint) TO #{APP_ROLE};
          END IF;
        END
        $$
      SQL
    end

    def drop(connection)
      connection.execute "DROP FUNCTION IF EXISTS #{NAME}(text, bigint)"
    end

    def next_version(aggregate_type:, aggregate_id:)
      connection = ActiveRecord::Base.connection
      connection.select_value(
        ActiveRecord::Base.sanitize_sql_array(
          [ "SELECT #{NAME}(?, ?::bigint)", aggregate_type.to_s, aggregate_id.to_s ]
        )
      ).to_i
    end
  end
end
