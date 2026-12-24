# frozen_string_literal: true

module TryOn
  # Processes an LGPD-gated try-on job: re-checks active consent, calls the
  # provider adapter, stores the generated result and delivers it to the
  # originating conversation when one exists.
  class ProcessJob < ApplicationJob
    queue_as :default

    def perform(try_on_job_id, tenant_id = nil)
      tenant = tenant_id.present? ? Tenant.find_by(id: tenant_id) : Current.tenant
      return if tenant.nil?

      ActiveRecord::Base.uncached do
        OmniModa::TenantContext.with_tenant(tenant, scope: "tenant") do
          process_try_on_job(tenant, try_on_job_id)
        end
      end
    end

    private

    def process_try_on_job(tenant, try_on_job_id)
      job = TryOnJob.find_by(id: try_on_job_id)
      return if job.nil? || job.completed? || job.failed? || job.deleted? || job.expired?

      consent = job.try_on_consent
      unless consent&.active?
        fail_job(job, "LGPD consent is not active for this try-on request")
        return
      end

      job.update!(status: "processing")
      result = TryOn::ProviderClient.for(
        tenant: tenant,
        branch: job.branch,
        provider: job.provider
      ).generate(
        try_on_job: job,
        product: job.product,
        product_variant: job.product_variant,
        expires_at: job.expires_at
      )

      if result.success
        completion = CommandBus.dispatch(
          TryOn::Commands::CompleteTryOn,
          try_on_job: job,
          provider_result: result
        )
        deliver_result(completion.try_on_job) if completion.success
      else
        fail_job(job, result.error)
      end
    rescue StandardError => e
      fail_job(job, sanitized_error(e)) if job
    end

    def fail_job(job, message)
      CommandBus.dispatch(TryOn::Commands::FailTryOn, try_on_job: job, error: sanitized_error(message))
    end

    def deliver_result(job)
      return if job.nil? || job.conversation.nil? || !job.result_photo.attached?

      media_url = result_media_url(job)
      CommandBus.dispatch(
        Messaging::Commands::SendOutboundMessage,
        conversation: job.conversation,
        content: I18n.t("try_on.messages.result_ready", product: job.product&.name),
        media_url: media_url,
        sender_name: I18n.t("try_on.sender_name"),
        metadata: {
          "try_on_job_id" => job.id,
          "authored_by" => "try_on"
        }
      )
    rescue ActiveRecord::RecordInvalid, ArgumentError, Pundit::NotAuthorizedError => e
      Rails.logger.warn("try_on.delivery_failed job_id=#{job&.id} error=#{sanitized_error(e)}")
    end

    def result_media_url(job)
      host = ENV.fetch("APP_BASE_URL", "http://localhost:3001")
      Rails.application.routes.url_helpers.rails_blob_url(job.result_photo, host: host)
    end

    def sanitized_error(error)
      message = error.respond_to?(:message) ? error.message : error.to_s
      message.to_s.strip.truncate(1000)
    end
  end
end
