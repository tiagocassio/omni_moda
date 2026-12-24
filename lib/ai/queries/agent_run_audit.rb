# frozen_string_literal: true

module Ai
  module Queries
    # Audit list for the admin agent runs screen. CTE filters runs inside the
    # tenant scope; hydration eager-loads conversation, branch and tool calls.
    class AgentRunAudit < ApplicationQuery
      Result = Data.define(:runs, :counts)

      RUNS_SQL = <<~SQL
        WITH filtered AS (
          SELECT ar.id, ar.created_at
          FROM agent_runs ar
          LEFT JOIN conversations c ON c.id = ar.conversation_id
          WHERE ar.id IN ({{scope}})
            AND ar.tenant_id = :tenant_id
            AND (:status = '' OR ar.status = :status)
            AND (
              :q = ''
              OR COALESCE(c.customer_name, '') ILIKE :pattern
              OR COALESCE(c.external_user_id, '') ILIKE :pattern
              OR COALESCE(ar.response_text, '') ILIKE :pattern
              OR COALESCE(ar.error_message, '') ILIKE :pattern
            )
        )
        SELECT filtered.id
        FROM filtered
        ORDER BY filtered.created_at DESC, filtered.id DESC
      SQL

      COUNTS_SQL = <<~SQL
        WITH filtered AS (
          SELECT ar.status
          FROM agent_runs ar
          LEFT JOIN conversations c ON c.id = ar.conversation_id
          WHERE ar.id IN ({{scope}})
            AND ar.tenant_id = :tenant_id
            AND (
              :status = ''
              OR ar.status = :status
            )
            AND (
              :q = ''
              OR COALESCE(c.customer_name, '') ILIKE :pattern
              OR COALESCE(c.external_user_id, '') ILIKE :pattern
              OR COALESCE(ar.response_text, '') ILIKE :pattern
              OR COALESCE(ar.error_message, '') ILIKE :pattern
            )
        )
        SELECT filtered.status, COUNT(*) AS total
        FROM filtered
        GROUP BY filtered.status
      SQL

      private_constant :RUNS_SQL, :COUNTS_SQL

      def initialize(scope:, tenant:, params: {})
        @scope = scope
        @tenant = tenant
        @params = normalize_params(params)
      end

      def call
        runs = hydrate(select_all(RUNS_SQL, binds).map { |row| row["id"] })
        counts = select_all(COUNTS_SQL, binds).to_h { |row| [ row["status"], row["total"].to_i ] }
        Result.new(runs: runs, counts: counts)
      end

      private

      def hydrate(ids)
        return [] if ids.empty?

        runs_by_id = AgentRun.includes(:conversation, :branch, :tool_calls)
          .where(id: ids).index_by(&:id)
        ids.filter_map do |id|
          run = runs_by_id[id]
          next if run.nil?

          ordered_calls = run.tool_calls.sort_by { |call| [ call.created_at, call.id ] }
          run.association(:tool_calls).target = ordered_calls
          run
        end
      end

      def select_all(sql, binds)
        ActiveRecord::Base.connection.select_all(
          self.class.sanitize_with_fragments(sql, binds, scope: @scope.select(:id).to_sql)
        ).to_a
      end

      def binds
        {
          tenant_id: @tenant.id,
          status: status,
          q: q,
          pattern: pattern
        }
      end

      def normalize_params(params)
        raw = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h
        raw.with_indifferent_access.slice(:status, :q)
      end

      def status
        value = @params[:status].to_s
        AgentRun::STATUSES.include?(value) ? value : ""
      end

      def q
        @params[:q].to_s.strip
      end

      def pattern
        "%#{ActiveRecord::Base.sanitize_sql_like(q)}%"
      end
    end
  end
end
