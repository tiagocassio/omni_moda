# frozen_string_literal: true

module TryOn
  module Queries
    # Admin audit read for try-on jobs. The CTE filters jobs inside RLS and
    # hydration eager-loads metadata relations without loading image binaries.
    class TryOnAudit < ApplicationQuery
      Result = Data.define(:jobs, :counts) do
        def items
          jobs
        end

        def try_on_jobs
          jobs
        end

        def status_counts
          counts
        end
      end

      JOBS_SQL = <<~SQL
        WITH filtered AS (
          SELECT tj.id, tj.created_at
          FROM try_on_jobs tj
          LEFT JOIN try_on_consents tc ON tc.id = tj.try_on_consent_id
          LEFT JOIN conversations c ON c.id = tj.conversation_id
          LEFT JOIN products p ON p.id = tj.product_id
          WHERE tj.id IN ({{scope}})
            AND tj.tenant_id = :tenant_id
            AND (:status = '' OR tj.status = :status)
            AND (:branch_id = '' OR tj.branch_id = NULLIF(:branch_id, '')::uuid)
            AND (
              :q = ''
              OR COALESCE(tc.external_user_id, '') ILIKE :pattern
              OR COALESCE(c.customer_name, '') ILIKE :pattern
              OR COALESCE(p.name, '') ILIKE :pattern
              OR COALESCE(tj.provider, '') ILIKE :pattern
            )
        )
        SELECT filtered.id
        FROM filtered
        ORDER BY filtered.created_at DESC, filtered.id DESC
      SQL

      COUNTS_SQL = <<~SQL
        WITH filtered AS (
          SELECT tj.status
          FROM try_on_jobs tj
          LEFT JOIN try_on_consents tc ON tc.id = tj.try_on_consent_id
          LEFT JOIN conversations c ON c.id = tj.conversation_id
          LEFT JOIN products p ON p.id = tj.product_id
          WHERE tj.id IN ({{scope}})
            AND tj.tenant_id = :tenant_id
            AND (:branch_id = '' OR tj.branch_id = NULLIF(:branch_id, '')::uuid)
            AND (
              :q = ''
              OR COALESCE(tc.external_user_id, '') ILIKE :pattern
              OR COALESCE(c.customer_name, '') ILIKE :pattern
              OR COALESCE(p.name, '') ILIKE :pattern
              OR COALESCE(tj.provider, '') ILIKE :pattern
            )
        )
        SELECT filtered.status, COUNT(*) AS total
        FROM filtered
        GROUP BY filtered.status
      SQL

      private_constant :JOBS_SQL, :COUNTS_SQL

      def initialize(scope:, tenant:, params: {})
        @scope = scope
        @tenant = tenant
        @params = normalize_params(params)
      end

      def call
        jobs = hydrate(select_all(JOBS_SQL, binds).map { |row| row["id"] })
        counts = select_all(COUNTS_SQL, binds).to_h { |row| [ row["status"], row["total"].to_i ] }
        Result.new(jobs: jobs, counts: counts)
      end

      private

      def hydrate(ids)
        return [] if ids.empty?

        jobs_by_id = TryOnJob.includes(:branch, :try_on_consent, :product, :product_variant, :conversation)
          .with_attached_source_photo
          .with_attached_result_photo
          .where(id: ids)
          .index_by(&:id)
        ids.filter_map { |id| jobs_by_id[id] }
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
          branch_id: branch_id,
          q: q,
          pattern: pattern
        }
      end

      def normalize_params(params)
        raw = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h
        raw.with_indifferent_access.slice(:status, :branch_id, :q)
      end

      def status
        value = @params[:status].to_s
        TryOnJob::STATUSES.include?(value) ? value : ""
      end

      def branch_id
        @params[:branch_id].to_s.presence || ""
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
