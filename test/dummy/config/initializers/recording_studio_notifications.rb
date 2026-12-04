# frozen_string_literal: true

RecordingStudioNotifications.configure do |config|
  # Keep demo delivery on the request thread.
  config.deliver_later = false
end

Rails.application.config.to_prepare do
  RecordingStudioNotifications.register_notification_type(
    :push_demo,
    label_key: "dummy.notifications.types.push_demo.label",
    title_key: "dummy.notifications.push_demo.title",
    body_key: "dummy.notifications.push_demo.body",
    trigger_key: "dummy.notifications.push_demo.trigger",
    params: %i[label],
    sample_params: { label: "Test ping" },
    category: :general,
    default_channels: %i[in_app email push],
    available_channels: %i[in_app email push]
  )
end
