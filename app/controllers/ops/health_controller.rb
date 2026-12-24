# frozen_string_literal: true

class Ops::HealthController < ApplicationController
  skip_before_action :require_authentication
  skip_after_action :verify_authorized
  before_action :authorize_ops_request

  def show
    result = OmniModa::OperationsStatus.call
    render json: result.to_h, status: result.ok? ? :ok : :service_unavailable
  rescue StandardError => e
    # Keep operational probes free of exception messages and tenant data.
    Rails.logger.error("ops.health.failed class=#{e.class.name}")
    render json: { status: "degraded", error: "operations_status_unavailable" },
           status: :service_unavailable
  end

  private

  def authorize_ops_request
    token = ENV["OPS_HEALTH_TOKEN"].presence
    return if token.blank?

    provided = request.headers["X-Ops-Token"].presence ||
      request.headers["Authorization"].to_s.delete_prefix("Bearer ").presence
    authorized = provided.present? && ActiveSupport::SecurityUtils.secure_compare(
      Digest::SHA256.hexdigest(provided.to_s),
      Digest::SHA256.hexdigest(token)
    )
    head :unauthorized unless authorized
  end
end
