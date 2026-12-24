# frozen_string_literal: true

module TryOn
  module Commands
    class FailTryOn < ApplicationCommand
      Result = Data.define(:success, :try_on_job, :error) do
        def job
          try_on_job
        end
      end

      def initialize(try_on_job: nil, job: nil, error: nil, message: nil, status: "failed")
        @try_on_job = try_on_job || job
        @error_message = (error || message).to_s.strip.truncate(1000).presence || "try-on processing failed"
        @status = status.to_s == "expired" ? "expired" : "failed"
      end

      def call
        result = nil
        write_transaction do
          result = fail_job
        end
        result
      rescue ActiveRecord::RecordInvalid, ActiveRecord::StatementInvalid => e
        Result.new(success: false, try_on_job: @try_on_job, error: e.message)
      end

      private

      def fail_job
        job = TryOnJob.lock.find_by(id: @try_on_job&.id)
        return Result.new(success: false, try_on_job: @try_on_job, error: "try-on job not found") if job.nil?
        return Result.new(success: false, try_on_job: job, error: "try-on job was deleted") if job.deleted?
        return Result.new(success: true, try_on_job: job, error: nil) if job.completed?

        job.update!(status: @status, error_message: @error_message)
        record_failed_event(job)
        Result.new(success: true, try_on_job: job, error: @error_message)
      end

      def record_failed_event(job)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::TRY_ON_FAILED_EVENT,
          aggregate_type: "TryOnJob",
          aggregate_id: job.id,
          payload: {
            try_on_job_id: job.id,
            consent_id: job.try_on_consent_id,
            branch_id: job.branch_id,
            conversation_id: job.conversation_id,
            product_id: job.product_id,
            product_variant_id: job.product_variant_id,
            status: job.status,
            provider: job.provider,
            error_message: job.error_message
          }.compact,
          branch_id: job.branch_id
        )
      end
    end
  end
end
