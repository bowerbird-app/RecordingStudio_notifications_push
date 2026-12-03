# frozen_string_literal: true

require "test_helper"

class FcmAdapterTest < Minitest::Test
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
  end

  def test_delivers_to_active_installations_and_succeeds_when_one_ok
    installations = [
      FakeInstallation.new(fid: "fid-1"),
      FakeInstallation.new(fid: "fid-2")
    ]
    client = FakeClient.new([
                              { ok: false, status: 404, disable: true, error_message: "NOT_FOUND" },
                              { ok: true, status: 200, disable: false }
                            ])
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: client,
      installation_class: FakeInstallationClass.new(installations)
    )

    assert adapter.deliver(
      notification: Notification.new(
        id: "n1",
        title: "Hello",
        body: "World",
        url: "/pages/1",
        recipient: FakeRecipient.new(id: "user-1"),
        notification_type: :generic
      ),
      delivery: Delivery.new("d1")
    )

    assert_equal 2, client.calls.size
    assert_equal "fid-1", client.calls.first[:token]
    assert_equal "n1", client.calls.first.dig(:data, "notification_id")
    assert_nil client.calls.first.dig(:data, "icon")
    assert installations.first.disabled_at
    assert installations.last.seen
  end

  def test_includes_icon_from_notification_metadata
    installations = [FakeInstallation.new(fid: "fid-1")]
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: client,
      installation_class: FakeInstallationClass.new(installations)
    )

    assert adapter.deliver(
      notification: Notification.new(
        id: "n-icon",
        title: "Coral",
        body: "Banner",
        url: "/pages/1",
        recipient: FakeRecipient.new(id: "user-1"),
        metadata: { icon: "/push-icon-coral.png" },
        notification_type: :generic
      ),
      delivery: Delivery.new("d-icon")
    )

    assert_equal "/push-icon-coral.png", client.calls.first.dig(:data, "icon")
    assert_equal "/push-icon-coral.png", client.calls.first.dig(:data, "image")
  end

  def test_fcm_link_is_the_https_notification_open_url
    installations = [FakeInstallation.new(fid: "fid-1")]
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: client,
      installation_class: FakeInstallationClass.new(installations)
    )
    notification = Notification.new(
      id: "n1",
      title: "Hello",
      url: "/pages/1",
      recipient: FakeRecipient.new(id: "user-1"),
      notification_type: :generic
    )
    draw_notification_routes
    app = application_with_mailer_host("push.example")

    Rails.stub(:application, app) do
      assert adapter.deliver(notification: notification, delivery: Delivery.new("d1"))
    end

    assert_equal "/pages/1", client.calls.first[:url]
    assert_match(%r{\Ahttps://push\.example/}, client.calls.first[:link].to_s)
    assert_includes client.calls.first[:link], "n1"
  end

  def test_missing_host_delivers_without_an_open_link
    installations = [FakeInstallation.new(fid: "fid-1")]
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: client,
      installation_class: FakeInstallationClass.new(installations)
    )
    notification = Notification.new(
      id: "n1",
      title: "Hello",
      url: "/pages/1",
      recipient: FakeRecipient.new(id: "user-1"),
      notification_type: :generic
    )

    Rails.stub(:application, application_with_mailer_host(nil)) do
      assert adapter.deliver(notification: notification, delivery: Delivery.new("d1"))
    end

    assert_nil client.calls.first[:link]
    posted = RecordingStudioNotificationsPush::FcmClient::Payload.body("fid-1", client.calls.first)
    refute posted.dig(:message, :webpush).key?(:fcm_options)
  end

  def test_notification_url_argument_errors_still_raise
    installations = [FakeInstallation.new(fid: "fid-1")]
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: FakeClient.new([{ ok: true, status: 200, disable: false }]),
      installation_class: FakeInstallationClass.new(installations)
    )
    notification = Notification.new(
      id: "n1",
      title: "Hello",
      url: "/pages/1",
      recipient: FakeRecipient.new(id: "user-1"),
      notification_type: :generic
    )

    Rails.stub(:application, application_with_mailer_host("push.example")) do
      RecordingStudioNotifications.stub(:notification_url, ->(*) { raise ArgumentError, "bad open url" }) do
        error = assert_raises(ArgumentError) do
          adapter.deliver(notification: notification, delivery: Delivery.new("d1"))
        end
        assert_equal "bad open url", error.message
      end
    end
  end

  def draw_notification_routes
    routes = RecordingStudioNotifications::Engine.routes
    return if routes.named_routes.names.include?(:open_notification)

    load File.join(Gem.loaded_specs.fetch("recording_studio_notifications").full_gem_path, "config/routes.rb")
  end

  def application_with_mailer_host(host)
    routes = Object.new
    routes.define_singleton_method(:default_url_options) { {} }
    mailer = Object.new
    mailer.define_singleton_method(:default_url_options) { host.present? ? { host: host, protocol: "https" } : {} }
    config = Object.new
    config.define_singleton_method(:action_mailer) { mailer }
    app = Object.new
    app.define_singleton_method(:routes) { routes }
    app.define_singleton_method(:config) { config }
    app
  end

  def test_raises_when_no_installations
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: FakeClient.new([]),
      installation_class: FakeInstallationClass.new([])
    )

    error = assert_raises(RecordingStudioNotificationsPush::DeliveryError) do
      adapter.deliver(
        notification: Notification.new(
          id: "n1",
          title: "Hello",
          recipient: FakeRecipient.new(id: "user-1"),
          notification_type: :generic
        ),
        delivery: Delivery.new("d1")
      )
    end
    assert_match(/no active push installations/, error.message)
    refute adapter.available_for?(recipient: FakeRecipient.new(id: "user-1"))
  end

  def test_raises_when_all_sends_fail
    installations = [FakeInstallation.new(fid: "fid-1")]
    client = FakeClient.new([{ ok: false, status: 500, disable: false, error_message: "boom" }])
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: client,
      installation_class: FakeInstallationClass.new(installations)
    )

    error = assert_raises(RecordingStudioNotificationsPush::DeliveryError) do
      adapter.deliver(
        notification: Notification.new(
          id: "n1",
          title: "Hello",
          recipient: FakeRecipient.new(id: "user-1"),
          notification_type: :generic
        ),
        delivery: Delivery.new("d1")
      )
    end
    assert_match(/boom/, error.message)
  end

  def test_missing_service_account_surfaces_from_client
    configuration = RecordingStudioNotificationsPush::Configuration.new
    configuration.firebase_project_id = "demo"
    configuration.firebase_service_account_json = nil
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: configuration,
      installation_class: FakeInstallationClass.new([FakeInstallation.new(fid: "fid-1")])
    )

    error = assert_raises(RecordingStudioNotificationsPush::DeliveryError) do
      adapter.deliver(
        notification: Notification.new(
          id: "n1",
          title: "Hello",
          recipient: FakeRecipient.new(id: "user-1"),
          notification_type: :generic
        ),
        delivery: Delivery.new("d1")
      )
    end
    assert_match(/FIREBASE_SERVICE_ACCOUNT_JSON/, error.message)
  end

  def test_resolved_delivery_payload_is_used_without_persisting_code
    installations = [FakeInstallation.new(fid: "fid-1")]
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: client,
      installation_class: FakeInstallationClass.new(installations)
    )
    notification = Notification.new(
      id: "n-otp",
      title: "Safe title",
      body: nil,
      recipient: FakeRecipient.new(id: "user-1"),
      notification_type: :login_otp
    )
    delivery = Delivery.new("d-otp")

    RecordingStudioNotifications.register_delivery_payload_resolver(:login_otp) do |notification:, delivery:|
      raise "unexpected notification" unless notification.id == "n-otp"
      raise "unexpected delivery" unless delivery.id == "d-otp"

      { title: "Your sign-in code", body: "123456 is your code." }
    end

    adapter.deliver(notification: notification, delivery: delivery)

    assert_equal "Your sign-in code", client.calls.first[:title]
    assert_equal "123456 is your code.", client.calls.first[:body]
    assert_nil notification.body
  end

  def test_a_missing_token_disables_that_installation_and_still_sends_to_the_others
    blank = FakeInstallation.new(fid: nil)
    ready = FakeInstallation.new(fid: "fid-ok")
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: client,
      installation_class: FakeInstallationClass.new([blank, ready])
    )

    assert adapter.deliver(
      notification: Notification.new(
        id: "n1",
        title: "Hello",
        recipient: FakeRecipient.new(id: "user-1"),
        notification_type: :generic
      ),
      delivery: Delivery.new("d1")
    )

    assert blank.disabled_at
    assert ready.seen
    tokens = client.calls.map { |call| call[:token] }
    assert_equal ["fid-ok"], tokens
  end

  def test_fallback_title_follows_the_recipient_locale
    client = deliver_payload(title: "  ", locale: :fr)

    assert_equal "Avis", client.calls.first[:title]
  end

  def test_unavailable_recipient_locale_falls_back_to_the_default_locale
    client = deliver_payload(title: "  ", locale: "de", viewer_locale: :fr)

    assert_equal "Notification", client.calls.first[:title]
  end

  def test_blank_delivery_payload_ignores_notification_title_and_body
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: client,
      installation_class: FakeInstallationClass.new([FakeInstallation.new(fid: "fid-1")])
    )
    notification = Notification.new(
      id: "n-column",
      title: "Column title",
      body: "Column body",
      recipient: FakeRecipient.new(id: "user-1"),
      notification_type: :adapter_column_probe
    )
    RecordingStudioNotifications.register_delivery_payload_resolver(:adapter_column_probe) do
      { title: " ", body: " " }
    end

    adapter.deliver(notification: notification, delivery: Delivery.new("d-column"))

    assert_equal "Notification", client.calls.first[:title]
    assert_nil client.calls.first[:body]
  end

  def test_delivery_payload_is_sent_when_title_and_body_cannot_be_read
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: client,
      installation_class: FakeInstallationClass.new([FakeInstallation.new(fid: "fid-1")])
    )
    notification = Notification.new(
      id: "n-rendered",
      recipient: FakeRecipient.new(id: "user-1"),
      notification_type: :adapter_rendered_probe
    )
    notification.define_singleton_method(:title) { raise "read title" }
    notification.define_singleton_method(:body) { raise "read body" }
    RecordingStudioNotifications.register_delivery_payload_resolver(:adapter_rendered_probe) do
      { title: "From the payload", body: "Rendered body" }
    end

    adapter.deliver(notification: notification, delivery: Delivery.new("d-rendered"))

    assert_equal "From the payload", client.calls.first[:title]
    assert_equal "Rendered body", client.calls.first[:body]
  end

  def deliver_payload(title:, locale:, viewer_locale: :en)
    available = I18n.available_locales
    previous = I18n.locale
    I18n.available_locales = %i[en fr]
    I18n.locale = viewer_locale
    I18n.backend.store_translations(
      :fr,
      recording_studio: { notifications_push: { payloads: { fallback_title: "Avis" } } }
    )
    client = FakeClient.new([{ ok: true, status: 200, disable: false }])
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: client,
      installation_class: FakeInstallationClass.new([FakeInstallation.new(fid: "fid-1")])
    )
    recipient = FakeRecipient.new(id: "user-locale")
    recipient.define_singleton_method(:locale) { locale }
    adapter.deliver(
      notification: Notification.new(
        id: "n-locale",
        title: title,
        recipient: recipient,
        notification_type: :generic
      ),
      delivery: Delivery.new("d-locale")
    )
    client
  ensure
    I18n.available_locales = available
    I18n.locale = previous
  end

  def test_delivery_fails_when_every_installation_is_missing_a_token
    blank = FakeInstallation.new(fid: " ")
    client = FakeClient.new([])
    adapter = RecordingStudioNotificationsPush::FcmAdapter.new(
      configuration: @configuration,
      client: client,
      installation_class: FakeInstallationClass.new([blank])
    )

    error = assert_raises(RecordingStudioNotificationsPush::DeliveryError) do
      adapter.deliver(
        notification: Notification.new(
          id: "n1",
          title: "Hello",
          recipient: FakeRecipient.new(id: "user-1"),
          notification_type: :generic
        ),
        delivery: Delivery.new("d1")
      )
    end

    assert_match(/missing_token/, error.message)
    assert blank.disabled_at
    assert_empty client.calls
  end
end
