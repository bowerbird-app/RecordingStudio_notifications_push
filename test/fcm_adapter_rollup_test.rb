# frozen_string_literal: true

require "test_helper"
require "action_controller"

class FcmAdapterRollupTest < Minitest::Test
  class FakeRecipient
    attr_reader :id

    def initialize(id:)
      @id = id
    end
  end

  Notification = Struct.new(:id, :title, :body, :url, :recipient, :metadata, :notification_type, keyword_init: true) do
    def to_param
      id
    end
  end
  Delivery = Struct.new(:id)

  class FakeInstallation
    attr_accessor :firebase_installation_id, :legacy_fcm_token, :disabled_at, :seen

    def initialize(fid:, legacy: nil)
      @firebase_installation_id = fid
      @legacy_fcm_token = legacy
      @disabled_at = nil
      @seen = false
    end

    def delivery_token
      firebase_installation_id.to_s.presence || legacy_fcm_token.to_s.presence
    end

    def disable!(reason: nil)
      _ = reason
      @disabled_at = Time.now
      self
    end

    def touch_seen!
      @seen = true
    end
  end

  class FakeInstallationClass
    def initialize(records)
      @records = records
    end

    def active
      self
    end

    def for_recipient(_recipient)
      self
    end

    def to_a
      @records
    end

    def exists?
      @records.any?
    end
  end

  class FakeClient
    attr_reader :calls

    def initialize(results)
      @results = results.dup
      @calls = []
    end

    def send_message(**kwargs)
      @calls << kwargs
      @results.shift || { ok: false, status: 500, disable: false, error_message: "exhausted" }
    end
  end

  def setup
    @configuration = RecordingStudioNotificationsPush::Configuration.new
    @configuration.firebase_project_id = "demo-project"
    @configuration.firebase_service_account_json = '{"type":"service_account"}'
    @recipient = FakeRecipient.new(id: "user-1")
    draw_notification_routes
  end

  def test_rollup_requires_notifications
    error = assert_raises(ArgumentError) { deliver_rollup(notifications: [], deliveries: []) }
    assert_equal "notifications are required", error.message
  end

  def test_rollup_requires_matching_deliveries
    error = assert_raises(ArgumentError) do
      deliver_rollup(notifications: [build_notification], deliveries: [])
    end
    assert_equal "deliveries must match notifications", error.message
  end

  def test_rollup_rejects_mixed_recipients
    notifications = [
      build_notification(id: "n1", recipient: FakeRecipient.new(id: "user-1")),
      build_notification(id: "n2", recipient: FakeRecipient.new(id: "user-2"))
    ]

    error = assert_raises(ArgumentError) do
      deliver_rollup(notifications: notifications, deliveries: [Delivery.new("d1"), Delivery.new("d2")])
    end
    assert_equal "rollup notifications must share one recipient", error.message
  end

  def test_rollup_rejects_mixed_notification_types
    notifications = [
      build_notification(id: "n1", notification_type: :generic),
      build_notification(id: "n2", notification_type: :page_comment)
    ]

    error = assert_raises(ArgumentError) do
      deliver_rollup(notifications: notifications, deliveries: [Delivery.new("d1"), Delivery.new("d2")])
    end
    assert_equal "rollup notifications must share one notification type", error.message
  end

  def test_single_item_rollup_uses_the_notification_payload
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = build_adapter(client: client, installations: [FakeInstallation.new(fid: "fid-1")])
    notification = build_notification(title: "Hello", body: "World", url: "/pages/1")

    assert adapter.deliver_rollup(
      notifications: [notification],
      deliveries: [Delivery.new("d1")],
      rollup_key: "daily/user-1/generic",
      cadence: :daily,
      period_starts_at: Time.utc(2026, 12, 23),
      period_ends_at: Time.utc(2026, 12, 24),
      idempotency_key: "daily/user-1/generic"
    )

    assert_equal 1, client.calls.size
    assert_equal "Hello", client.calls.first[:title]
    assert_equal "World", client.calls.first[:body]
    assert_equal "/pages/1", client.calls.first[:url]
    assert_equal "n1", client.calls.first.dig(:data, "notification_id")
    assert_nil client.calls.first.dig(:data, "rollup_key")
  end

  def test_multi_item_rollup_sends_one_summary_push
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = build_adapter(client: client, installations: [FakeInstallation.new(fid: "fid-1")])
    notifications = [build_notification(id: "n1"), build_notification(id: "n2")]

    Rails.stub(:application, application_with_mailer_host(nil)) do
      stub_inbox_path("/notifications") do
        assert adapter.deliver_rollup(
          notifications: notifications,
          deliveries: [Delivery.new("d1"), Delivery.new("d2")],
          rollup_key: "daily/user-1/generic",
          cadence: :daily,
          period_starts_at: Time.utc(2026, 12, 23),
          period_ends_at: Time.utc(2026, 12, 24),
          idempotency_key: "daily/user-1/generic"
        )
      end
    end

    payload = client.calls.first
    assert_equal 1, client.calls.size
    assert_equal "2 notifications", payload[:title]
    assert_equal "Open your inbox to read them.", payload[:body]
    assert_equal "/notifications", payload[:url]
    assert_nil payload[:link]
    assert_equal "daily/user-1/generic", payload.dig(:data, "rollup_key")
    assert_equal 2, payload.dig(:data, "notification_count")
    assert_equal :daily, payload.dig(:data, "cadence")
    assert_equal "daily/user-1/generic", payload.dig(:data, "idempotency_key")
    refute payload[:data].key?("token")
  end

  def test_multi_item_rollup_uses_https_inbox_link_when_host_is_set
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = build_adapter(client: client, installations: [FakeInstallation.new(fid: "fid-1")])

    Rails.stub(:application, application_with_mailer_host("push.example")) do
      stub_inbox_path("/notifications") do
        adapter.deliver_rollup(
          notifications: [build_notification(id: "n1"), build_notification(id: "n2")],
          deliveries: [Delivery.new("d1"), Delivery.new("d2")],
          rollup_key: "daily/user-1/generic",
          cadence: :daily,
          period_starts_at: Time.utc(2026, 12, 23),
          period_ends_at: Time.utc(2026, 12, 24)
        )
      end
    end

    assert_equal "/notifications", client.calls.first[:url]
    assert_equal "https://push.example/notifications", client.calls.first[:link]
    posted = RecordingStudioNotificationsPush::FcmClient::Payload.body("fid-1", client.calls.first)
    assert_equal "https://push.example/notifications", posted.dig(:message, :webpush, :fcm_options, :link)
  end

  def test_multi_item_rollup_keeps_a_non_default_mount_path
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = build_adapter(client: client, installations: [FakeInstallation.new(fid: "fid-1")])

    Rails.stub(:application, application_with_mailer_host("push.example")) do
      stub_inbox_path("/inbox") do
        adapter.deliver_rollup(
          notifications: [build_notification(id: "n1"), build_notification(id: "n2")],
          deliveries: [Delivery.new("d1"), Delivery.new("d2")],
          rollup_key: "weekly/user-1/generic",
          cadence: :weekly,
          period_starts_at: Time.utc(2026, 12, 21),
          period_ends_at: Time.utc(2026, 12, 28)
        )
      end
    end

    assert_equal "/inbox", client.calls.first[:url]
    assert_equal "https://push.example/inbox", client.calls.first[:link]
  end

  def test_multi_item_rollup_copy_follows_the_recipient_locale
    available = I18n.available_locales
    previous = I18n.locale
    I18n.available_locales = %i[en fr]
    I18n.backend.store_translations(
      :fr,
      recording_studio: {
        notifications_push: {
          payloads: {
            rollup_title: { one: "1 notification", other: "%{count} notifications" }, # rubocop:disable Style/FormatStringToken
            rollup_body: { one: "Ouvrez votre boîte.", other: "Ouvrez votre boîte pour les lire." }
          }
        }
      }
    )
    recipient = FakeRecipient.new(id: "user-fr")
    recipient.define_singleton_method(:locale) { :fr }
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = build_adapter(client: client, installations: [FakeInstallation.new(fid: "fid-1")])

    Rails.stub(:application, application_with_mailer_host(nil)) do
      stub_inbox_path("/notifications") do
        adapter.deliver_rollup(
          notifications: [
            build_notification(id: "n1", recipient: recipient),
            build_notification(id: "n2", recipient: recipient)
          ],
          deliveries: [Delivery.new("d1"), Delivery.new("d2")],
          rollup_key: "daily/user-fr/generic",
          cadence: :daily,
          period_starts_at: Time.utc(2026, 12, 23),
          period_ends_at: Time.utc(2026, 12, 24)
        )
      end
    end

    assert_equal "2 notifications", client.calls.first[:title]
    assert_equal "Ouvrez votre boîte pour les lire.", client.calls.first[:body]
  ensure
    I18n.available_locales = available
    I18n.locale = previous
  end

  def test_unavailable_recipient_locale_falls_back_for_rollup_copy
    available = I18n.available_locales
    previous = I18n.locale
    I18n.available_locales = %i[en fr]
    I18n.locale = :fr
    recipient = FakeRecipient.new(id: "user-de")
    recipient.define_singleton_method(:locale) { "de" }
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = build_adapter(client: client, installations: [FakeInstallation.new(fid: "fid-1")])

    Rails.stub(:application, application_with_mailer_host(nil)) do
      stub_inbox_path("/notifications") do
        adapter.deliver_rollup(
          notifications: [
            build_notification(id: "n1", recipient: recipient),
            build_notification(id: "n2", recipient: recipient)
          ],
          deliveries: [Delivery.new("d1"), Delivery.new("d2")],
          rollup_key: "daily/user-de/generic",
          cadence: :daily,
          period_starts_at: Time.utc(2026, 12, 23),
          period_ends_at: Time.utc(2026, 12, 24)
        )
      end
    end

    assert_equal "2 notifications", client.calls.first[:title]
    assert_equal "Open your inbox to read them.", client.calls.first[:body]
  ensure
    I18n.available_locales = available
    I18n.locale = previous
  end

  def test_partial_multi_device_failure_returns_true_and_disables_invalid_tokens
    installations = [
      FakeInstallation.new(fid: "fid-1"),
      FakeInstallation.new(fid: "fid-2")
    ]
    client = FakeClient.new([
                              { ok: false, status: 404, disable: true, error_message: "UNREGISTERED" },
                              { ok: true, status: 200, disable: false }
                            ])
    adapter = build_adapter(client: client, installations: installations)

    Rails.stub(:application, application_with_mailer_host(nil)) do
      stub_inbox_path("/notifications") do
        assert adapter.deliver_rollup(
          notifications: [build_notification(id: "n1"), build_notification(id: "n2")],
          deliveries: [Delivery.new("d1"), Delivery.new("d2")],
          rollup_key: "daily/user-1/generic",
          cadence: :daily,
          period_starts_at: Time.utc(2026, 12, 23),
          period_ends_at: Time.utc(2026, 12, 24)
        )
      end
    end

    assert_equal 2, client.calls.size
    assert installations.first.disabled_at
    assert installations.last.seen
  end

  def test_rollup_raises_when_every_device_fails
    installations = [FakeInstallation.new(fid: "fid-1")]
    client = FakeClient.new([{ ok: false, status: 500, disable: false, error_message: "boom" }])
    adapter = build_adapter(client: client, installations: installations)

    error = assert_raises(RecordingStudioNotificationsPush::DeliveryError) do
      Rails.stub(:application, application_with_mailer_host(nil)) do
        stub_inbox_path("/notifications") do
          adapter.deliver_rollup(
            notifications: [build_notification(id: "n1"), build_notification(id: "n2")],
            deliveries: [Delivery.new("d1"), Delivery.new("d2")],
            rollup_key: "daily/user-1/generic",
            cadence: :daily,
            period_starts_at: Time.utc(2026, 12, 23),
            period_ends_at: Time.utc(2026, 12, 24)
          )
        end
      end
    end
    assert_match(/boom/, error.message)
  end

  def test_rollup_raises_when_there_are_no_active_installations
    adapter = build_adapter(client: FakeClient.new([]), installations: [])

    error = assert_raises(RecordingStudioNotificationsPush::DeliveryError) do
      adapter.deliver_rollup(
        notifications: [build_notification(id: "n1"), build_notification(id: "n2")],
        deliveries: [Delivery.new("d1"), Delivery.new("d2")],
        rollup_key: "daily/user-1/generic",
        cadence: :daily,
        period_starts_at: Time.utc(2026, 12, 23),
        period_ends_at: Time.utc(2026, 12, 24)
      )
    end
    assert_match(/no active push installations/, error.message)
  end

  def test_rollup_omits_an_unsafe_inbox_path
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = build_adapter(client: client, installations: [FakeInstallation.new(fid: "fid-1")])

    Rails.stub(:application, application_with_mailer_host("push.example")) do
      stub_inbox_path("//evil.example") do
        adapter.deliver_rollup(
          notifications: [build_notification(id: "n1"), build_notification(id: "n2")],
          deliveries: [Delivery.new("d1"), Delivery.new("d2")],
          rollup_key: "daily/user-1/generic",
          cadence: :daily,
          period_starts_at: Time.utc(2026, 12, 23),
          period_ends_at: Time.utc(2026, 12, 24)
        )
      end
    end

    assert_nil client.calls.first[:url]
    assert_nil client.calls.first[:link]
  end

  private

  def deliver_rollup(notifications:, deliveries:)
    adapter = build_adapter(
      client: FakeClient.new([{ ok: true, status: 200, disable: false }]),
      installations: [FakeInstallation.new(fid: "fid-1")]
    )
    adapter.deliver_rollup(
      notifications: notifications,
      deliveries: deliveries,
      rollup_key: "daily/user-1/generic",
      cadence: :daily,
      period_starts_at: Time.utc(2026, 12, 23),
      period_ends_at: Time.utc(2026, 12, 24)
    )
  end

  def build_adapter(client:, installations:)
    RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: client,
      installation_class: FakeInstallationClass.new(installations)
    )
  end

  def build_notification(**overrides)
    Notification.new(
      {
        id: "n1",
        title: "Hello",
        body: "World",
        url: "/pages/1",
        recipient: @recipient,
        notification_type: :generic
      }.merge(overrides)
    )
  end

  def draw_notification_routes
    routes = RecordingStudioNotifications::Engine.routes
    return if routes.named_routes.names.include?(:root)

    load File.join(Gem.loaded_specs.fetch("recording_studio_notifications").full_gem_path, "config/routes.rb")
  end

  def stub_inbox_path(path, &)
    helpers = Object.new
    helpers.define_singleton_method(:root_path) { path }
    routes = Object.new
    routes.define_singleton_method(:url_helpers) { helpers }
    RecordingStudioNotifications::Engine.stub(:routes, routes, &)
  end

  def application_with_mailer_host(host)
    routes = Object.new
    routes.define_singleton_method(:default_url_options) { {} }
    routes.define_singleton_method(:url_helpers) { Object.new }
    mailer = Object.new
    mailer.define_singleton_method(:default_url_options) do
      host.present? ? { host: host, protocol: "https" } : {}
    end
    config = Object.new
    config.define_singleton_method(:action_mailer) { mailer }
    app = Object.new
    app.define_singleton_method(:routes) { routes }
    app.define_singleton_method(:config) { config }
    app
  end
end
