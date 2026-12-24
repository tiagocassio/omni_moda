# frozen_string_literal: true

module Webhooks
  class WhatsappController < BaseController
    def wuzapi
      tenant = tenant_for_slug
      return head :not_found if tenant.nil?

      payload = parsed_payload
      return head :bad_request unless payload.is_a?(Hash)

      branch = branch_for_request(tenant) || wuzapi_branch(tenant, payload)
      return head :forbidden unless whatsapp_token_valid?(tenant, branch)

      enqueue_incoming(tenant: tenant, branch: branch, channel: "whatsapp", payload: payload, driver: "wuzapi")
      head :ok
    end

    def meta_verify
      tenant = tenant_for_slug
      return head :not_found if tenant.nil?

      token = params["hub.verify_token"].to_s
      return head :forbidden unless meta_token_matches?(tenant, token)

      render plain: params["hub.challenge"].to_s, status: :ok
    end

    def meta_verify_root
      token = params["hub.verify_token"].to_s
      tenant = tenant_and_branch_for_token(
        %i[webhook_verify_token whatsapp_webhook_secret],
        token
      ).first
      return head :forbidden if tenant.nil?

      render plain: params["hub.challenge"].to_s, status: :ok
    end

    def meta_create
      tenant = tenant_for_slug
      return head :not_found if tenant.nil?

      payload = parsed_payload
      return head :bad_request unless payload.is_a?(Hash)

      branch = meta_branch(tenant, payload)
      secret = credential_for(tenant, branch, :instagram_app_secret) ||
               credential_for(tenant, branch, :whatsapp_webhook_secret)
      return head :forbidden unless signature_valid?(secret, request.raw_post)

      enqueue_incoming(tenant: tenant, branch: branch, channel: "whatsapp", payload: payload, driver: "meta_cloud")
      head :ok
    end

    private

    def tenant_for_slug
      slug = request.path_parameters[:store_slug].presence || params[:store_slug]
      Tenant.find_by(slug: slug.to_s.strip.downcase)
    end

    def whatsapp_token_valid?(tenant, branch)
      token = credential_for(tenant, branch, :whatsapp_access_token)
      return true if token.blank?

      provided = params[:token].presence ||
                 request.headers["token"].presence ||
                 request.headers["Authorization"].to_s.delete_prefix("Bearer ").presence
      token_match?(token, provided)
    end

    def wuzapi_branch(tenant, payload)
      branch_for_request(tenant) || begin
        data = payload["data"].is_a?(Hash) ? payload["data"] : payload
        info = data["Info"].is_a?(Hash) ? data["Info"] : {}
        phone = (info["Chat"] || data.dig("sender", "phone") || data["from"]).to_s.gsub(/\D/, "").presence
        branch_by(tenant, :whatsapp_phone, phone) || default_branch_for(tenant)
      end
    end

    def meta_branch(tenant, payload)
      phone_number_id = Array(payload["entry"]).flat_map do |entry|
        Array(entry["changes"]).filter_map { |change| change.dig("value", "metadata", "phone_number_id").presence }
      end.first
      branch_by(tenant, :whatsapp_phone_number_id, phone_number_id) || default_branch_for(tenant)
    end

    def meta_token_matches?(tenant, token)
      return false if token.blank?
      return true if token_match?(tenant.webhook_verify_token, token) ||
                     token_match?(tenant.whatsapp_webhook_secret, token)

      OmniModa::TenantContext.with(tenant) do
        tenant.branches.any? do |branch|
          token_match?(branch.webhook_verify_token, token) ||
            token_match?(branch.whatsapp_webhook_secret, token)
        end
      end
    end
  end
end
