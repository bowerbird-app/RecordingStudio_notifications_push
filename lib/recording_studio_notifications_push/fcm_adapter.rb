# frozen_string_literal: true

module RecordingStudioNotificationsPush
  # Channel adapter for RecordingStudioNotifications. Fans out one notification
  # to every active push installation for the recipient. Success requires at
  # least one successful FCM send. Missing service-account credentials raise
  # DeliveryError at send time. Grouped delivery implements deliver_rollup:
  # one notification uses the single-send path, and two or more send one
  # summary push that opens the Notifications inbox.
  class FcmAdapter
    def initialize(configuration: RecordingStudioNotificationsPush.configuration, client: nil,
                   installation_class: nil)
      @configuration = configuration
      @client = client
      @installation_class = installation_class
    end

    def deliver(notification:, delivery:)
      RecordingStudioNotifications.with_recipient_locale(notification&.recipient) do
        event = Event.wrap(notification, delivery: delivery)
        installation_delivery.call(event.recipient, build_send_payload(event, delivery))
      end
    end

    def deliver_rollup(notifications:, deliveries:, rollup_key:, cadence:, period_starts_at:, period_ends_at:, # rubocop:disable Metrics/ParameterLists,Metrics/MethodLength
                       idempotency_key: nil)
      rollup = Rollup.new(
        notifications: notifications,
        deliveries: deliveries,
        rollup_key: rollup_key,
        cadence: cadence,
        period_starts_at: period_starts_at,
        period_ends_at: period_ends_at,
        idempotency_key: idempotency_key
      )
      rollup.validate!
      return deliver(notification: rollup.notifications.first, delivery: rollup.deliveries.first) if rollup.single?

      RecordingStudioNotifications.with_recipient_locale(rollup.recipient) do
        installation_delivery.call(rollup.recipient, rollup.payload)
      end
    end

    def available_for?(recipient:, **)
      return false if recipient.nil?

      installation_class.active.for_recipient(recipient).exists?
    end

    private

    def build_send_payload(event, delivery)
      {
        title: event.title,
        body: event.body,
        url: event.url,
        link: open_link(event),
        data: message_data(event, delivery)
      }
    end

    def open_link(event)
      return if Rails.application.nil?
      return if default_url_host.blank?

      url = RecordingStudioNotifications.notification_url(event.source)
      url if Http.absolute_https?(url)
    end

    def default_url_host
      routes = Rails.application.routes.default_url_options || {}
      mailer = Rails.application.config.action_mailer.default_url_options || {}
      routes.merge(mailer.compact_blank).symbolize_keys[:host]
    end

    def message_data(event, delivery)
      {
        "notification_id" => event.id,
        "delivery_id" => delivery.respond_to?(:id) ? delivery.id : nil,
        "icon" => event.icon,
        "image" => event.image
      }.compact
    end

    def installation_delivery
      InstallationDelivery.new(client: client, installation_class: installation_class)
    end

    def client
      @client ||= FcmClient.new(configuration: @configuration)
    end

    def installation_class
      @installation_class || Installation
    end
  end
end
