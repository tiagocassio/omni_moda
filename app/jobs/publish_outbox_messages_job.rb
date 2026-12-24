# frozen_string_literal: true

class PublishOutboxMessagesJob < ApplicationJob
  queue_as :default

  # Overlapping runs are safe: claims use FOR UPDATE SKIP LOCKED.
  def perform
    PlatformOutboxPublisher.publish_pending!
    OutboxPublisher.publish_pending!
  end
end
