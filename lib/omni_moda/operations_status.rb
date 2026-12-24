# frozen_string_literal: true

require "yaml"

module OmniModa
  # Aggregates operational health signals without exposing tenant identifiers,
  # user data, tokens or stored media. Used by ops rake tasks and /up/ops.
  class OperationsStatus
    Result = Data.define(
      :status, :generated_at, :database, :outbox, :platform_outbox, :kafka, :recurring, :payments, :checks
    ) do
      def ok?
        status == "ok"
      end

      def degraded?
        !ok?
      end

      def to_h
        {
          "status" => status,
          "generated_at" => generated_at,
          "database" => database,
          "outbox" => outbox,
          "platform_outbox" => platform_outbox,
          "kafka" => kafka,
          "recurring" => recurring,
          "payments" => payments,
          "checks" => checks
        }
      end

      def as_json(_options = nil)
        to_h
      end
    end

    REQUIRED_RECURRING_JOBS = %w[
      PublishOutboxMessagesJob
      Inventory::ExpireReservationsJob
      TryOn::PurgeExpiredJob
    ].freeze
    DEFAULT_KAFKA_FRESHNESS_SECONDS = 3600
    DEFAULT_UNKNOWN_ATTEMPT_STALE_SECONDS = 900

    def self.call(now: Time.current)
      new(now: now).call
    end

    def initialize(now: Time.current)
      @now = now
      @stuck_after = ENV.fetch("OPS_OUTBOX_STUCK_AFTER_SECONDS", OutboxMessage::STALE_PUBLISHING_AFTER.to_i).to_i
      @kafka_freshness_seconds = ENV.fetch(
        "OPS_KAFKA_FRESHNESS_SECONDS", DEFAULT_KAFKA_FRESHNESS_SECONDS
      ).to_i
      @unknown_attempt_stale_seconds = ENV.fetch(
        "OPS_UNKNOWN_ATTEMPT_STALE_SECONDS", DEFAULT_UNKNOWN_ATTEMPT_STALE_SECONDS
      ).to_i
    end

    def call
      database = database_snapshot
      outbox = tenant_outbox_snapshot
      platform_outbox = platform_outbox_snapshot
      kafka = kafka_snapshot
      recurring = recurring_snapshot
      payments = payments_snapshot

      checks = payload(
        database: database[:role_safe] && database[:rls_enforced] && database[:schema_dump_no_comments],
        outbox: outbox[:stuck].zero? && outbox[:failed].zero?,
        platform_outbox: platform_outbox[:stuck].zero? && platform_outbox[:failed].zero?,
        kafka: kafka[:fresh],
        recurring: recurring[:configured],
        payments: payments[:healthy]
      )
      status = checks.values.all? ? "ok" : "degraded"

      Result.new(
        status: status,
        generated_at: @now.iso8601,
        database: database,
        outbox: outbox,
        platform_outbox: platform_outbox,
        kafka: kafka,
        recurring: recurring,
        payments: payments,
        checks: checks
      )
    end

    private

    def payload(hash)
      ActiveSupport::HashWithIndifferentAccess.new(hash)
    end

    def database_snapshot
      connection = ActiveRecord::Base.connection
      role_row = connection.select_one(
        "SELECT current_user AS role_name, rolsuper, rolbypassrls FROM pg_roles WHERE rolname = current_user"
      ) || {}
      rls_tables = (OmniModa::TenantRlsPolicies::TENANT_TABLES +
        OmniModa::TenantRlsPolicies::BRANCH_SCOPED_TABLES).uniq.map(&:to_s)
      enforced = connection.select_values(
        ActiveRecord::Base.sanitize_sql_array([
          "SELECT c.relname FROM pg_class c " \
          "JOIN pg_namespace n ON n.oid = c.relnamespace " \
          "WHERE n.nspname = 'public' AND c.relname IN (?) " \
          "AND c.relrowsecurity = true AND c.relforcerowsecurity = true",
          rls_tables
        ])
      )
      missing_rls = rls_tables - enforced
      role_safe = role_row["rolsuper"] == false && role_row["rolbypassrls"] == false

      payload(
        role: role_row["role_name"].to_s,
        superuser: role_row["rolsuper"] == true,
        bypass_rls: role_row["rolbypassrls"] == true,
        role_safe: role_safe,
        rls_enforced: missing_rls.empty?,
        rls_missing_tables: missing_rls,
        schema_dump_no_comments: schema_dump_no_comments?
      )
    end

    def schema_dump_no_comments?
      return false unless defined?(ActiveRecord::Tasks::DatabaseTasks)

      ActiveRecord::Tasks::DatabaseTasks.structure_dump_flags.to_a.include?("--no-comments")
    rescue StandardError
      false
    end

    def tenant_outbox_snapshot
      totals = empty_outbox_totals
      oldest_pending_at = nil
      last_published_at = nil

      Tenant.order(:id).find_each do |tenant|
        stats = OmniModa::TenantContext.with(tenant, scope: "tenant") do
          outbox_stats(OutboxMessage)
        end
        merge_outbox_totals!(totals, stats)
        oldest_pending_at = earliest(oldest_pending_at, stats[:oldest_pending_at])
        last_published_at = latest(last_published_at, stats[:last_published_at])
      end

      finalize_outbox(totals, oldest_pending_at, last_published_at)
    end

    def platform_outbox_snapshot
      stats = outbox_stats(PlatformOutboxMessage)
      finalize_outbox(stats, stats[:oldest_pending_at], stats[:last_published_at])
    end

    def empty_outbox_totals
      {
        total: 0, pending: 0, publishing: 0, published: 0, failed: 0,
        failed_permanent: 0, failed_retryable: 0, stuck: 0
      }
    end

    def outbox_stats(model)
      statuses = model.group(:status).count
      failed = statuses.fetch("failed", 0)
      permanent = model.failed.where(permanent_failure: true).count
      {
        total: statuses.values.sum,
        pending: statuses.fetch("pending", 0),
        publishing: statuses.fetch("publishing", 0),
        published: statuses.fetch("published", 0),
        failed: failed,
        failed_permanent: permanent,
        failed_retryable: failed - permanent,
        stuck: model.stale_publishing(stale_after: @stuck_after.seconds).count,
        oldest_pending_at: model.pending.minimum(:created_at),
        last_published_at: model.where(status: "published").maximum(:published_at)
      }
    end

    def merge_outbox_totals!(totals, stats)
      totals.each_key { |key| totals[key] += stats.fetch(key, 0) }
    end

    def finalize_outbox(totals, oldest_pending_at, last_published_at)
      payload(
        total: totals[:total],
        pending: totals[:pending],
        publishing: totals[:publishing],
        published: totals[:published],
        failed: totals[:failed],
        failed_permanent: totals[:failed_permanent],
        failed_retryable: totals[:failed_retryable],
        stuck: totals[:stuck],
        stuck_after_seconds: @stuck_after,
        oldest_pending_age_seconds: age_in_seconds(oldest_pending_at),
        last_published_at: last_published_at&.iso8601
      )
    end

    def kafka_snapshot
      threshold = @now - @kafka_freshness_seconds.seconds
      scope = KafkaProcessedEvent
      total = scope.count
      last_processed_at = scope.maximum(:processed_at)
      recent = scope.where("processed_at >= ?", threshold).count
      consumer_groups = scope.group(:consumer_group).maximum(:processed_at).map do |group, latest|
        payload(consumer_group: group, last_processed_at: latest&.iso8601)
      end.sort_by { |entry| entry[:consumer_group].to_s }
      fresh = last_processed_at.nil? || last_processed_at >= threshold

      payload(
        total_processed_events: total,
        recent_processed_events: recent,
        freshness_seconds: @kafka_freshness_seconds,
        last_processed_at: last_processed_at&.iso8601,
        fresh: fresh,
        consumer_groups: consumer_groups
      )
    end

    def recurring_snapshot
      yaml = YAML.safe_load_file(Rails.root.join("config/recurring.yml"), aliases: true) || {}
      section = yaml[Rails.env] || yaml["production"] || yaml["development"] || {}
      jobs = section.each_with_object({}) do |(key, entry), result|
        next unless entry.is_a?(Hash)

        result[key] = payload(
          class: entry["class"],
          schedule: entry["schedule"],
          command: entry["command"].present?,
          queue: entry["queue"]
        )
      end
      scheduled_classes = jobs.values.filter_map { |entry| entry[:class] }.map(&:to_s)
      missing = REQUIRED_RECURRING_JOBS - scheduled_classes

      payload(
        environment: Rails.env.to_s,
        jobs: jobs,
        required_jobs: REQUIRED_RECURRING_JOBS,
        missing_jobs: missing,
        configured: missing.empty?
      )
    end

    def payments_snapshot
      integrations = PaymentIntegration.order(:provider).map do |integration|
        circuit = Payments::CircuitBreaker.state_for(integration.id, provider: integration.provider)
        payload(
          provider: integration.provider,
          active: integration.active,
          circuit_state: circuit["state"],
          circuit_failures: circuit["failures"],
          circuit_opened_until: circuit["opened_until"]
        )
      end
      totals = { total: 0, pending: 0, succeeded: 0, failed: 0, unknown: 0, unknown_stale: 0, failover: 0 }
      provider_totals = {}
      last_failure_at = nil

      Tenant.order(:id).find_each do |tenant|
        stats = OmniModa::TenantContext.with(tenant, scope: "tenant") do
          statuses = PaymentAttempt.group(:status).count
          provider_rows = PaymentAttempt.group(:provider, :status).count
          succeeded_orders = PaymentAttempt.where(status: "succeeded").distinct.pluck(:order_id)
          failover = PaymentAttempt.where(status: "failed", order_id: succeeded_orders).count
          {
            statuses: statuses,
            provider_rows: provider_rows,
            unknown_stale: PaymentAttempt.where(status: "unknown")
              .where("started_at < ?", @now - @unknown_attempt_stale_seconds.seconds).count,
            failover: failover,
            last_failure_at: PaymentAttempt.where(status: "failed").maximum(:finished_at)
          }
        end
        merge_payment_stats!(totals, provider_totals, stats[:statuses], stats[:provider_rows])
        totals[:unknown_stale] += stats[:unknown_stale]
        totals[:failover] += stats[:failover]
        last_failure_at = latest(last_failure_at, stats[:last_failure_at])
      end
      totals[:total] = totals.values_at(:pending, :succeeded, :failed, :unknown).sum
      healthy = integrations.none? { |entry| entry[:circuit_state] == "open" } && totals[:unknown_stale].zero?

      payload(
        integrations: integrations,
        providers: provider_totals.sort.to_h,
        attempts: totals,
        unknown_stale_after_seconds: @unknown_attempt_stale_seconds,
        last_failure_at: last_failure_at&.iso8601,
        healthy: healthy
      )
    end

    def merge_payment_stats!(totals, provider_totals, statuses, provider_rows)
      %i[pending succeeded failed unknown].each do |status|
        value = statuses.fetch(status.to_s, 0)
        totals[status] += value
      end
      provider_rows.each do |(provider, status), count|
        provider_totals[provider.to_s] ||= payload(pending: 0, succeeded: 0, failed: 0, unknown: 0)
        provider_totals[provider.to_s][status.to_sym] += count
      end
    end

    def age_in_seconds(timestamp)
      return nil if timestamp.nil?

      [ (@now - timestamp).to_i, 0 ].max
    end

    def earliest(current, candidate)
      return candidate if current.nil?

      candidate && candidate < current ? candidate : current
    end

    def latest(current, candidate)
      return candidate if current.nil?

      candidate && candidate > current ? candidate : current
    end
  end
end
