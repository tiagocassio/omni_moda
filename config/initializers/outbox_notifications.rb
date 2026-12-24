# frozen_string_literal: true

ActiveSupport::Notifications.subscribe("outbox.publish_failed") do |*args|
  event = ActiveSupport::Notifications::Event.new(*args)
  payload = event.payload

  Rails.logger.warn(
    "[OutboxPublisher] publish_failed " \
    "message_id=#{payload[:message_id]} " \
    "tenant_id=#{payload[:tenant_id]} " \
    "error_class=#{payload[:error_class]} " \
    "error_message=#{payload[:error_message]}"
  )
end
