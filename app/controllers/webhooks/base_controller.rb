# frozen_string_literal: true

require "digest"
require "openssl"

module Webhooks
  class BaseController < ApplicationController
    skip_before_action :require_authentication
    skip_before_action :set_current_user
    skip_around_action :ensure_known_tenant_subdomain
    skip_after_action :verify_authorized
    skip_forgery_protection

    private

    def parsed_payload
      @parsed_payload ||= JSON.parse(request.raw_post.presence || "{}")
    rescue JSON::ParserError
      nil
    end

    def enqueue_incoming(tenant:, branch:, channel:, payload:, driver: nil)
      Messaging::ProcessIncomingMessageJob.perform_later(
        tenant_id: tenant.id,
        branch_id: branch&.id,
        channel: channel,
        payload: payload,
        driver: driver
      )
    end

    def default_branch_for(tenant)
      OmniModa::TenantContext.with(tenant) { tenant.headquarters_branch }
    end

    def branch_by(tenant, attribute, value)
      return if value.blank?

      OmniModa::TenantContext.with(tenant) do
        tenant.branches.find_by(attribute => value)
      end
    end

    def branch_for_request(tenant)
      identifier = params[:branch_id].presence ||
                   request.headers["X-OmniModa-Branch"].presence ||
                   request.headers["X-Branch-Id"].presence
      return if identifier.blank?

      OmniModa::TenantContext.with(tenant) do
        tenant.branches.find_by(id: identifier) || tenant.branches.find_by(slug: identifier)
      end
    end

    def tenant_and_branch_for_token(fields, token)
      Array(fields).each do |field|
        Tenant.find_each do |tenant|
          return [ tenant, nil ] if token_match?(tenant.public_send(field), token)

          branch = OmniModa::TenantContext.with(tenant) do
            tenant.branches.find { |candidate| token_match?(candidate.public_send(field), token) }
          end
          return [ tenant, branch ] if branch
        end
      end
      [ nil, nil ]
    end

    def token_match?(stored, provided)
      return false if stored.blank? || provided.blank?

      ActiveSupport::SecurityUtils.secure_compare(
        Digest::SHA256.hexdigest(stored.to_s),
        Digest::SHA256.hexdigest(provided.to_s)
      )
    end

    def signature_valid?(secret, raw_body)
      return true if secret.blank?

      signature = request.headers["X-Hub-Signature-256"].to_s
      return false if signature.blank?

      expected = "sha256=#{OpenSSL::HMAC.hexdigest("SHA256", secret.to_s, raw_body.to_s)}"
      ActiveSupport::SecurityUtils.secure_compare(expected, signature)
    end

    def credential_for(tenant, branch, name)
      branch_value = branch.public_send(name) if branch&.respond_to?(name)
      return branch_value if branch_value.present?

      tenant.public_send(name) if tenant.respond_to?(name)
    end

    def tenant_and_branch_for_instagram(payload)
      account_ids = Array(payload["entry"]).filter_map { |entry| entry["id"].presence }
      if account_ids.empty?
        account_ids = [ payload["instagram_user_id"].presence, payload["account_id"].presence ].compact
      end

      account_ids.each do |account_id|
        tenant = Tenant.find_by(instagram_user_id: account_id)
        return [ tenant, default_branch_for(tenant) ] if tenant

        Tenant.find_each do |candidate|
          branch = branch_by(candidate, :instagram_user_id, account_id)
          return [ candidate, branch ] if branch
        end
      end
      [ nil, nil ]
    end
  end
end
