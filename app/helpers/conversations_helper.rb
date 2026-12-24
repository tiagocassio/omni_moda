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
end
