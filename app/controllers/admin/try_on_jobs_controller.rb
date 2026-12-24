# frozen_string_literal: true

module Admin
  class TryOnJobsController < BaseController
    before_action :set_try_on_job, only: %i[show revoke purge]

    def index
      authorize TryOnJob
      load_audit
    end

    def show
      authorize @try_on_job
    end

    def revoke
      authorize @try_on_job, :manage?

      consent = @try_on_job.try_on_consent
      result =
        if consent.nil?
          nil
        else
          CommandBus.dispatch(
            TryOn::Commands::RevokeConsent,
            consent: consent,
            tenant: Current.tenant,
            branch: @try_on_job.branch,
            conversation: @try_on_job.conversation
          )
        end

      if result&.success
        redirect_to admin_try_on_job_path(@try_on_job), notice: t("try_on_jobs.flash.revoked")
      else
        redirect_to admin_try_on_job_path(@try_on_job),
                    alert: result&.error.presence || t("try_on_jobs.flash.revoke_failed")
      end
    end

    def purge
      authorize @try_on_job, :manage?

      result = CommandBus.dispatch(
        TryOn::Commands::PurgeExpiredTryOns,
        tenant: Current.tenant,
        job: @try_on_job
      )

      if result.success
        redirect_to admin_try_on_job_path(@try_on_job), notice: t("try_on_jobs.flash.purged")
      else
        redirect_to admin_try_on_job_path(@try_on_job),
                    alert: result.errors.first.presence || t("try_on_jobs.flash.purge_failed")
      end
    end

    private

    def load_audit
      @result = QueryBus.ask(
        TryOn::Queries::TryOnAudit,
        scope: Current.tenant.try_on_jobs,
        tenant: Current.tenant,
        params: params
      )
      @jobs = @result.jobs
      @counts = @result.counts
      @branches = Current.tenant.branches.order(:name)
    end

    def set_try_on_job
      @try_on_job = Current.tenant.try_on_jobs
        .includes(:branch, :try_on_consent, :product, :product_variant, :conversation)
        .find(params[:id])
    end
  end
end
