# frozen_string_literal: true

module TryOn
  module Commands
    class PurgeExpiredTryOns < ApplicationCommand
      Result = Data.define(:success, :purged_count, :jobs, :errors) do
        def purged_jobs
          jobs
        end

        def expired_count
          purged_count
        end
      end

      def initialize(tenant: nil, now: Time.current, limit: nil, job: nil, try_on_job: nil, job_id: nil)
        @tenant = tenant
        @now = now
        @limit = limit
        @job = job || try_on_job
        @job_id = job_id || @job&.id
      end

      def call
        if @job_id.present?
          process_target
        elsif @tenant
          process_for(@tenant)
        elsif OmniModa::TenantContext.current && Current.tenant
          process_for(Current.tenant)
        else
          process_all_tenants
        end
      end

      private

      def process_all_tenants
        total = 0
        all_jobs = []
        all_errors = []

        Tenant.find_each do |tenant|
          result = OmniModa::TenantContext.with(tenant, scope: "tenant") { process_under_context(tenant) }
          total += result.purged_count
          all_jobs.concat(result.jobs)
          all_errors.concat(result.errors)
        end

        Result.new(success: true, purged_count: total, jobs: all_jobs, errors: all_errors)
      end

      def process_for(tenant)
        if OmniModa::TenantContext.current && Current.tenant&.id == tenant.id
          process_under_context(tenant)
        else
          OmniModa::TenantContext.with(tenant, scope: "tenant") { process_under_context(tenant) }
        end
      end

      def process_target
        tenant = @tenant || @job&.tenant
        return Result.new(success: false, purged_count: 0, jobs: [], errors: [ "tenant is required" ]) if tenant.nil?

        process_for(tenant)
      end

      def process_under_context(tenant)
        @tenant = tenant
        purged = []
        errors = []

        write_transaction do
          jobs = candidate_jobs
          jobs.each do |job|
            begin
              purge_job(job)
              purged << job
            rescue ActiveRecord::RecordInvalid, ActiveRecord::StatementInvalid, ActiveStorage::Error => e
              errors << "#{job.id}: #{e.message}"
            end
          end
        end

        Result.new(success: errors.empty?, purged_count: purged.size, jobs: purged, errors: errors)
      end

      def candidate_jobs
        if @job_id.present?
          job = TryOnJob.lock.find_by(id: @job_id)
          return [] if job.nil? || job.deleted?
          return [ job ]
        end

        ids = TryOnJob.due_for_purge(@now).order(:id).pluck(:id)
        relation = TryOnJob.where(id: ids).lock.order(:id)
        relation = relation.limit(@limit) if @limit
        relation.to_a
      end

      def purge_job(job)
        prior_status = job.status
        reason = purge_reason(job)
        purge_attachments(job)
        job.update!(
          status: "deleted",
          deleted_at: @now,
          metadata: job.metadata.to_h.merge(
            "purged_at" => @now.iso8601,
            "purge_reason" => reason,
            "prior_status" => prior_status
          )
        )
        record_purged_event(job, prior_status, reason)
      end

      def purge_attachments(job)
        job.source_photo.purge if job.source_photo.attached?
        job.result_photo.purge if job.result_photo.attached?
      end

      def purge_reason(job)
        return "manual" if @job_id.present?
        return "revoked" if job.try_on_consent&.revoked_at.present?
        return "expired" if job.expires_at.present? && job.expires_at <= @now

        "expired"
      end

      def record_purged_event(job, prior_status, reason)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::TRY_ON_PURGED_EVENT,
          aggregate_type: "TryOnJob",
          aggregate_id: job.id,
          payload: {
            try_on_job_id: job.id,
            consent_id: job.try_on_consent_id,
            branch_id: job.branch_id,
            product_id: job.product_id,
            product_variant_id: job.product_variant_id,
            prior_status: prior_status,
            status: job.status,
            deleted_at: job.deleted_at&.iso8601,
            purge_reason: reason
          }.compact,
          branch_id: job.branch_id
        )
      end
    end
  end
end
