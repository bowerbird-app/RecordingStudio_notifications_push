# frozen_string_literal: true

module RecordingStudioNotificationsPush
  # Builds one summary FCM payload for a grouped Notifications delivery.
  class Rollup
    def initialize(notifications:, deliveries:, rollup_key:, cadence:, period_starts_at:, period_ends_at:, # rubocop:disable Metrics/ParameterLists
                   idempotency_key: nil)
      @notifications = Array(notifications)
      @deliveries = Array(deliveries)
      @rollup_key = rollup_key
      @cadence = cadence
      @period_starts_at = period_starts_at
      @period_ends_at = period_ends_at
      @idempotency_key = idempotency_key
    end

    attr_reader :notifications, :deliveries

    def validate!
      raise ArgumentError, "notifications are required" if notifications.empty?
      raise ArgumentError, "deliveries must match notifications" unless notifications.size == deliveries.size
      raise ArgumentError, "rollup notifications must share one recipient" unless one_recipient?
      raise ArgumentError, "rollup notifications must share one notification type" unless one_type?
    end

    def single?
      notifications.one?
    end

    def recipient
      notifications.first.recipient if notifications.first.respond_to?(:recipient)
    end

    def payload
      path = Inbox.url
      {
        title: Copy.t("payloads.rollup_title", count: notifications.size),
        body: Copy.t("payloads.rollup_body", count: notifications.size),
        url: path,
        link: Inbox.link(path),
        data: data
      }
    end

    private

    def one_recipient?
      notifications.map { |notification| recipient_identity(recipient_for(notification)) }.uniq.one?
    end

    def one_type?
      notifications.map { |notification| type_for(notification) }.uniq.one?
    end

    def recipient_for(notification)
      notification.recipient if notification.respond_to?(:recipient)
    end

    def type_for(notification)
      return notification.notification_type.to_s if notification.respond_to?(:notification_type)

      notification[:notification_type].to_s if notification.respond_to?(:[])
    end

    def recipient_identity(recipient)
      return [:missing] if recipient.nil?

      id = recipient.id if recipient.respond_to?(:id)
      if id.to_s.strip.present?
        [recipient.class.name.presence || recipient.class.to_s, id.to_s]
      else
        [:object, recipient.object_id]
      end
    end

    def data
      {
        "rollup_key" => @rollup_key,
        "notification_count" => notifications.size,
        "cadence" => @cadence,
        "period_starts_at" => iso8601_time(@period_starts_at),
        "period_ends_at" => iso8601_time(@period_ends_at),
        "idempotency_key" => @idempotency_key
      }.compact
    end

    def iso8601_time(value)
      return if value.nil?
      return value.utc.iso8601 if value.respond_to?(:utc)

      value.to_s.presence
    end

    module Inbox
      module_function

      def url
        path = mounted_path
        return unless path
        return path if RecordingStudioNotifications::UrlSafety.safe?(path)

        nil
      end

      def link(path)
        return if path.blank?
        return unless rails_application?
        return if default_url_options[:host].blank?

        absolute = absolute_https_url(path)
        absolute if Http.absolute_https?(absolute)
      end

      def mounted_path
        normalize(resolve(engine_path, mount_path))
      rescue NoMethodError, ActionController::UrlGenerationError
        normalize(mount_path)
      end

      def engine_path
        helpers = RecordingStudioNotifications::Engine.routes.url_helpers
        return helpers.root_path if helpers.respond_to?(:root_path)

        helpers.notifications_path if helpers.respond_to?(:notifications_path)
      end

      def mount_path
        return unless rails_application?

        helpers = Rails.application.routes.url_helpers
        return unless helpers.respond_to?(:recording_studio_notifications_path)

        helpers.recording_studio_notifications_path
      rescue NoMethodError
        nil
      end

      def resolve(engine_path, mount_path)
        engine = engine_path.to_s
        mount = mount_path.to_s
        return engine if mount.blank?
        return mount if engine.blank? || engine == "/"
        return engine if engine == mount || engine.start_with?("#{mount}/")

        joined = "#{mount.chomp('/')}/#{engine.delete_prefix('/')}"
        joined.start_with?("/") ? joined : "/#{joined}"
      end

      def normalize(path)
        value = path.to_s
        return if value.blank?
        return value if value == "/"

        value.delete_suffix("/")
      end

      def absolute_https_url(path)
        options = default_url_options
        protocol = options[:protocol].to_s.delete_suffix("://").presence || "https"
        URI::Generic.build(
          scheme: protocol,
          host: options[:host],
          port: options[:port].presence&.to_i,
          path: path
        ).to_s
      rescue URI::InvalidComponentError, URI::InvalidURIError
        nil
      end

      def default_url_options
        return {} unless rails_application?

        routes = Rails.application.routes.default_url_options || {}
        mailer = Rails.application.config.action_mailer.default_url_options || {}
        routes.merge(mailer.compact_blank).symbolize_keys
      end

      def rails_application?
        defined?(Rails) && !Rails.application.nil?
      end
    end
  end
end
