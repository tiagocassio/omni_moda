# frozen_string_literal: true

require "json"

namespace :ops do
  desc "Print operational status JSON for outbox, Kafka freshness, recurring jobs and database role/RLS"
  task status: :environment do
    puts JSON.pretty_generate(OmniModa::OperationsStatus.call.to_h)
  end

  desc "Exit non-zero when any operational check is degraded"
  task check: :environment do
    result = OmniModa::OperationsStatus.call
    puts JSON.pretty_generate(result.to_h)
    next if result.ok?

    failed = result.checks.reject { |_key, ok| ok }.keys.join(", ")
    abort "Operations status degraded: #{failed}"
  end

  desc "Verify current database role, forced RLS and pg_dump --no-comments compatibility"
  task verify_database: :environment do
    database = OmniModa::OperationsStatus.call.database
    puts JSON.pretty_generate(database)
    expected = database[:role_safe] && database[:rls_enforced] && database[:schema_dump_no_comments]
    next if expected

    abort "Database verification failed: role_safe=#{database[:role_safe]} " \
          "rls_enforced=#{database[:rls_enforced]} schema_dump_no_comments=#{database[:schema_dump_no_comments]}"
  end
end
