# frozen_string_literal: true

require "digest"

module Storefronts
  # Public LGPD consent and virtual try-on flow on the root-domain storefront.
  # Every action opens the store tenant context explicitly because the root
  # domain runs without a tenant subdomain.
  class TryOnController < ApplicationController
    skip_before_action :require_authentication
    skip_after_action :verify_authorized

    def consent
      tenant = tenant_for_storefront
      return render_not_found if tenant.nil?

      OmniModa::TenantContext.with(tenant, scope: "tenant") do
        if consent_declined?
          redirect_to storefront_path(tenant.slug), alert: t("storefront.try_on.consent_declined")
          return
        end

        result = CommandBus.dispatch(
          TryOn::Commands::GrantConsent,
          tenant: tenant,
          branch: tenant.headquarters_branch,
          channel: "storefront",
          external_user_id: external_user_ref,
          consent_version: consent_version_param,
          ip_hash: Digest::SHA256.hexdigest(request.remote_ip.to_s),
          user_agent_hash: Digest::SHA256.hexdigest(request.user_agent.to_s),
          metadata: { "source" => "storefront", "storefront_slug" => tenant.slug }
        )

        if result.success
          redirect_to storefront_path(tenant.slug), notice: t("storefront.try_on.consent_granted")
        else
          redirect_to storefront_path(tenant.slug),
                      alert: result.error.presence || t("storefront.try_on.consent_failed")
        end
      end
    end

    def create
      tenant = tenant_for_storefront
      return render_not_found if tenant.nil?

      OmniModa::TenantContext.with(tenant, scope: "tenant") do
        variant = find_variant(tenant)
        if variant.nil?
          redirect_to storefront_path(tenant.slug), alert: t("storefront.try_on.variant_unavailable")
          return
        end

        result = CommandBus.dispatch(
          TryOn::Commands::RequestTryOn,
          tenant: tenant,
          branch: variant.branch,
          product: variant.product,
          product_variant: variant,
          source_photo: source_photo_param,
          channel: "storefront",
          external_user_id: external_user_ref,
          metadata: { "source" => "storefront", "storefront_slug" => tenant.slug }
        )

        if result.success
          redirect_to storefront_try_on_path(tenant.slug, result.try_on_job.id),
                      notice: t("storefront.try_on.requested")
        else
          redirect_to storefront_path(tenant.slug),
                      alert: result.error.presence || t("storefront.try_on.request_failed")
        end
      end
    end

    def show
      tenant = tenant_for_storefront
      return render_not_found if tenant.nil?

      OmniModa::TenantContext.with(tenant, scope: "tenant") do
        @tenant = tenant
        @try_on_job = tenant.try_on_jobs
          .includes(:branch, :try_on_consent, :product, :product_variant, :conversation)
          .find_by(id: params[:id])
        return render_not_found if @try_on_job.nil?

        @consent = @try_on_job.try_on_consent
        @product = @try_on_job.product
        @variant = @try_on_job.product_variant || @product&.product_variants&.first
        @result_available = @try_on_job.result_photo.attached? && !@try_on_job.deleted?
        render :show
      end
    end

    def revoke
      tenant = tenant_for_storefront
      return render_not_found if tenant.nil?

      OmniModa::TenantContext.with(tenant, scope: "tenant") do
        job = tenant.try_on_jobs.includes(:try_on_consent, :conversation).find_by(id: params[:id])
        return render_not_found if job.nil?

        revoke_job(job, tenant)
        redirect_to storefront_path(tenant.slug), notice: t("storefront.try_on.revoked")
      end
    end

    def revoke_consent
      tenant = tenant_for_storefront
      return render_not_found if tenant.nil?

      OmniModa::TenantContext.with(tenant, scope: "tenant") do
        consent = TryOnConsent.recent.find_by(
          tenant_id: tenant.id,
          channel: "storefront",
          external_user_id: external_user_ref
        )
        if consent
          CommandBus.dispatch(
            TryOn::Commands::RevokeConsent,
            consent: consent,
            tenant: tenant,
            branch: consent.branch
          )
        end
        redirect_to storefront_path(tenant.slug), notice: t("storefront.try_on.revoked")
      end
    end

    private

    def revoke_job(job, tenant)
      consent = job.try_on_consent
      if consent
        CommandBus.dispatch(
          TryOn::Commands::RevokeConsent,
          consent: consent,
          tenant: tenant,
          branch: job.branch,
          conversation: job.conversation
        )
      end
      CommandBus.dispatch(TryOn::Commands::PurgeExpiredTryOns, tenant: tenant, job: job)
    end

    def tenant_for_storefront
      Tenant.find_by(slug: params[:store_slug].to_s.strip.downcase)
    end

    def find_variant(tenant)
      scope = ProductVariant.where(tenant_id: tenant.id)
      variant_id = request_value(:product_variant_id).presence || request_value(:variant_id).presence
      variant =
        if variant_id.present? && valid_uuid?(variant_id)
          scope.find_by(id: variant_id)
        elsif request_value(:sku).present?
          scope.where("UPPER(sku) = ?", request_value(:sku).to_s.strip.upcase).first
        end
      return nil if variant.nil? || variant.product.nil? || !variant.product.active?

      variant
    end

    def source_photo_param
      nested = params[:try_on].presence || params[:try_on_job].presence
      (nested.respond_to?(:[]) && nested[:source_photo].presence) || params[:source_photo].presence
    end

    def consent_version_param
      nested = params[:try_on_consent].presence || params[:consent_record].presence
      (nested.respond_to?(:[]) && nested[:consent_version].presence) ||
        params[:consent_version].presence ||
        ENV.fetch("TRY_ON_CONSENT_VERSION", "1.0")
    end

    def consent_declined?
      values = [
        params[:consent],
        params[:granted],
        params.dig(:try_on_consent, :consent),
        params.dig(:try_on_consent, :granted)
      ].compact
      return false if values.empty?

      values.all? { |value| %w[0 false no off].include?(value.to_s.strip.downcase) }
    end

    def external_user_ref
      provided = params[:external_user_id].presence ||
        params[:customer_contact].presence ||
        params[:customer_email].presence ||
        request_value(:external_user_id).presence
      if provided.present?
        session[:storefront_try_on_ref] = provided.to_s.strip
      else
        session[:storefront_try_on_ref] ||= SecureRandom.uuid
      end
      session[:storefront_try_on_ref]
    end

    def request_value(key)
      nested = params[:try_on].presence || params[:try_on_consent].presence || params[:try_on_job].presence
      value = nested[key] if nested.respond_to?(:[])
      value.presence || params[key]
    end

    def valid_uuid?(value)
      value.to_s.match?(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i)
    end
  end
end
