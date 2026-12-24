# frozen_string_literal: true

module ConversationsHelper
  STATUS_BADGE_VARIANTS = {
    "open" => :info,
    "handoff" => :warning,
    "closed" => :neutral
  }.freeze

  def conversation_status_variant(status)
    STATUS_BADGE_VARIANTS.fetch(status.to_s, :neutral)
  end

  AGENT_RUN_STATUS_BADGE_VARIANTS = {
    "queued" => :neutral,
    "running" => :info,
    "completed" => :success,
    "handoff" => :warning,
    "failed" => :error
  }.freeze

  def agent_run_status_variant(status)
    AGENT_RUN_STATUS_BADGE_VARIANTS.fetch(status.to_s, :neutral)
  end
end
