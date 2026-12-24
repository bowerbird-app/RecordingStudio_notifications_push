# frozen_string_literal: true

require "test_helper"

class PushRollupDeliveryTest < ActiveSupport::TestCase
  class FakeClient
    attr_reader :calls

    def initialize
      @calls = []
    end

    def send_message(**kwargs)
      @calls << kwargs
      { ok: true, status: 200, disable: false }
    end
  end

  setup do
    @user = User.find_or_create_by!(email: "rollup-push@example.com") do |record|
      record.password = "Password123!"
      record.password_confirmation = "Password123!"
    end
    @original_rollup = RecordingStudioNotifications.configuration.rollup_delivery_enabled
    RecordingStudioNotifications.configuration.rollup_delivery_enabled = true
    @original_raise = RecordingStudioNotifications.configuration.raise_on_delivery_error
    RecordingStudioNotifications.configuration.raise_on_delivery_error = true
    register_rollup_type
    @installation = RecordingStudioNotificationsPush::Installation.upsert!(
      recipient: @user,
      firebase_installation_id: "fid-rollup-#{SecureRandom.hex(4)}"
    )
    @client = FakeClient.new
    @original_adapter = RecordingStudioNotifications.channels.fetch(:push)
    RecordingStudioNotifications.register_channel(
      :push,
      RecordingStudioNotificationsPush::FcmAdapter.new(client: @client)
    )
  end

  teardown do
    RecordingStudioNotifications.configuration.rollup_delivery_enabled = @original_rollup
    RecordingStudioNotifications.configuration.raise_on_delivery_error = @original_raise
    RecordingStudioNotifications.register_channel(:push, @original_adapter) if @original_adapter
    @installation&.destroy
  end

  test "notify with a grouped cadence does not raise for the push channel" do
    notification = notify_rollup("First ping", idempotency_key: "rollup-notify-1")

    delivery = notification.deliveries.find_by!(channel: "push")
    assert_equal "pending", delivery.status
    assert_equal true, delivery.metadata["rollup"]
    assert_empty @client.calls
  end

  test "fan out batch accepts the push channel for grouped delivery" do
    type = RecordingStudioNotifications.notification_types[:push_rollup]
    request = RecordingStudioNotifications::Services::FanOut::Request.new(
      notification_type: "push_rollup",
      type_definition: type,
      title_key: type.title_key,
      body_key: type.body_key,
      params: { label: "Fan ping" },
      url: nil,
      metadata: {},
      actor: @user,
      notifiable: nil,
      recording: nil,
      recording_id: nil,
      root_recording_id: nil,
      idempotency_key: "rollup-fan-#{SecureRandom.hex(4)}",
      idempotency_index: RecordingStudioNotifications::Services::FanOutBatch.idempotency_index_name,
      inbox: true,
      requested_channels: [:push],
      rollup_enabled: true,
      preference_table: true,
      thread_key: nil
    )

    outcome = RecordingStudioNotifications::Services::FanOutBatch.insert(request, [@user])

    assert_equal 1, outcome.inserted.size
    delivery = outcome.inserted.first.notification.deliveries.find_by!(channel: "push")
    assert_equal true, delivery.metadata["rollup"]
    assert_empty @client.calls
  end

  test "rollup delivery job sends one summary push for two grouped notifications" do
    first = notify_rollup("First ping", idempotency_key: "rollup-job-1")
    second = notify_rollup("Second ping", idempotency_key: "rollup-job-2")
    ends_at = Time.iso8601(first.deliveries.find_by!(channel: "push").metadata.fetch("period_ends_at"))

    travel_to(ends_at + 1.minute) do
      RecordingStudioNotifications::RollupDeliveryJob.perform_now
    end

    assert_equal 1, @client.calls.size
    payload = @client.calls.first
    assert_equal "2 notifications", payload[:title]
    assert_equal "Open your inbox to read them.", payload[:body]
    assert_equal "/notifications", payload[:url]
    assert_equal "https://example.com/notifications", payload[:link]
    assert_equal 2, payload.dig(:data, "notification_count")
    assert_equal "daily", payload.dig(:data, "cadence").to_s
    assert_equal first.deliveries.find_by!(channel: "push").reload.status, "delivered"
    assert_equal second.deliveries.find_by!(channel: "push").reload.status, "delivered"
    assert_equal "delivered", first.deliveries.find_by!(channel: "in_app").status
  end

  test "mounted inbox path is the notifications engine root" do
    assert_equal "/notifications",
                 RecordingStudioNotifications::Engine.routes.url_helpers.root_path.delete_suffix("/")
  end

  private

  def register_rollup_type
    return if RecordingStudioNotifications.notification_types[:push_rollup]

    RecordingStudioNotifications.register_notification_type(
      :push_rollup,
      label_key: "dummy.notifications.types.push_demo.label",
      title_key: "dummy.notifications.push_demo.title",
      body_key: "dummy.notifications.push_demo.body",
      trigger_key: "dummy.notifications.push_demo.trigger",
      params: %i[label],
      sample_params: { label: "Rollup ping" },
      category: :general,
      default_channels: %i[in_app push],
      available_channels: %i[in_app push],
      default_cadence: :daily,
      allowed_cadences: %i[daily]
    )
  end

  def notify_rollup(label, idempotency_key:)
    RecordingStudioNotifications.notify(
      notification_type: :push_rollup,
      recipient: @user,
      params: { label: label },
      channels: %i[in_app push],
      idempotency_key: idempotency_key,
      deliver_later: false
    )
  end
end
