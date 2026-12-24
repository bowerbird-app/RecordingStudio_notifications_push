# frozen_string_literal: true

module RecordingStudioNotificationsPush
  class InstallationDelivery
    def initialize(client:, installation_class:)
      @client = client
      @installation_class = installation_class
    end

    def call(recipient, payload)
      outcomes = installations_for(recipient).map { |installation| deliver_to_installation(installation, payload) }
      return true if outcomes.any? { |outcome| outcome[:ok] }

      last_error = outcomes.reverse.find { |outcome| outcome[:error] }&.dig(:error)
      raise DeliveryError, last_error.presence || "push delivery failed for all installations"
    end

    private

    def installations_for(recipient)
      raise DeliveryError, "notification recipient is required" if recipient.nil?

      installations = @installation_class.active.for_recipient(recipient).to_a
      raise DeliveryError, "no active push installations for recipient" if installations.empty?

      installations
    end

    def deliver_to_installation(installation, payload)
      token = installation.delivery_token
      if token.blank?
        installation.disable!(reason: "missing_token")
        return { ok: false, error: "missing_token" }
      end

      apply_send_result(installation, @client.send_message(token: token, **payload))
    rescue DeliveryError => e
      { ok: false, error: e.message }
    end

    def apply_send_result(installation, result)
      if result[:ok]
        installation.touch_seen!
        { ok: true }
      else
        error = result[:error_message].presence || "FCM send failed (HTTP #{result[:status]})"
        installation.disable!(reason: error) if result[:disable]
        { ok: false, error: error }
      end
    end
  end
end
