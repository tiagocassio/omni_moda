module Admin::TryOnJobsHelper
  STATUS_BADGE_VARIANTS = {
    "pending_consent" => :warning,
    "queued" => :info,
    "processing" => :info,
    "completed" => :success,
    "failed" => :error,
    "expired" => :warning,
    "deleted" => :neutral
  }.freeze

  CONSENT_BADGE_VARIANTS = {
    "active" => :success,
    "revoked" => :error,
    "expired" => :warning,
    "inactive" => :neutral
  }.freeze

  def try_on_status_variant(status)
    STATUS_BADGE_VARIANTS.fetch(status.to_s, :neutral)
  end

  def try_on_consent_state(consent)
    return "inactive" if consent.nil?
    return "revoked" if consent.revoked_at.present?
    return "expired" if consent.expires_at.present? && consent.expires_at <= Time.current

    "active"
  end

  def try_on_consent_variant(state)
    CONSENT_BADGE_VARIANTS.fetch(state.to_s, :neutral)
  end
end
