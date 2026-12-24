# frozen_string_literal: true

module Webhooks
  class InstagramController < BaseController
    def verify
      token = params["hub.verify_token"].to_s
      tenant = tenant_and_branch_for_token(
        %i[webhook_verify_token instagram_webhook_verify_token],
        token
      ).first
      return head :forbidden if tenant.nil?

      render plain: params["hub.challenge"].to_s, status: :ok
    end

    def create
      payload = parsed_payload
      return head :bad_request unless payload.is_a?(Hash)

      tenant, branch = tenant_and_branch_for_instagram(payload)
      return head :ok if tenant.nil? || branch.nil?

      secret = credential_for(tenant, branch, :instagram_app_secret)
      return head :forbidden unless signature_valid?(secret, request.raw_post)

      enqueue_incoming(tenant: tenant, branch: branch, channel: "instagram", payload: payload)
      head :ok
    end
  end
end
