# frozen_string_literal: true

require "stringio"

module TryOn
  module Commands
    class CompleteTryOn < ApplicationCommand
      Result = Data.define(:success, :try_on_job, :error) do
        def job
          try_on_job
        end
      end

      def initialize(try_on_job: nil, job: nil, provider_result: nil, image_data: nil, content_type: nil,
                     external_job_id: nil, raw_payload: nil)
        @try_on_job = try_on_job || job
        @provider_result = provider_result
        @image_data = image_data || provider_result&.image_data
        @content_type = content_type || provider_result&.content_type
        @external_job_id = external_job_id || provider_result&.external_job_id
        @raw_payload = raw_payload || provider_result&.raw_payload
      end

      def call
        result = nil
        write_transaction do
          result = complete_job
        end
        result
      rescue ActiveRecord::RecordInvalid, ActiveRecord::StatementInvalid, ActiveStorage::Error => e
        Result.new(success: false, try_on_job: @try_on_job, error: e.message)
      end

      private

      def complete_job
        job = TryOnJob.lock.find_by(id: @try_on_job&.id)
        return Result.new(success: false, try_on_job: @try_on_job, error: "try-on job not found") if job.nil?
        return Result.new(success: false, try_on_job: job, error: "try-on job was deleted") if job.deleted?
        return Result.new(success: true, try_on_job: job, error: nil) if job.completed?

        attach_result_photo(job)
        job.update!(
          status: "completed",
          completed_at: Time.current,
          external_job_id: @external_job_id.presence || job.external_job_id,
          error_message: nil,
          metadata: job.metadata.to_h.merge(
            "provider_payload" => @raw_payload.to_h.deep_stringify_keys
          )
        )
        record_completed_event(job)
        Result.new(success: true, try_on_job: job, error: nil)
      end

      def attach_result_photo(job)
        return if @image_data.blank?

        content_type = @content_type.presence || "image/png"
        extension = extension_for(content_type)
        job.result_photo.attach(
          io: StringIO.new(@image_data),
          filename: "try-on-#{job.id}.#{extension}",
          content_type: content_type
        )
        job.save!
      end

      def extension_for(content_type)
        case content_type.to_s
        when "image/jpeg" then "jpg"
        when "image/webp" then "webp"
        else "png"
        end
      end

      def record_completed_event(job)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::TRY_ON_COMPLETED_EVENT,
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
            external_job_id: job.external_job_id,
            completed_at: job.completed_at&.iso8601
          }.compact,
          branch_id: job.branch_id
        )
      end
    end
  end
end
