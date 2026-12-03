# frozen_string_literal: true

require "test_helper"

class EventTest < Minitest::Test
  Notification = Struct.new(:id, :title, :body, :url, :recipient, :metadata, :notification_type, keyword_init: true)

  def test_wrap_normalizes_title_body_and_url
    event = RecordingStudioNotificationsPush::Event.wrap(
      Notification.new(
        id: "1",
        title: "Hi\nthere",
        body: "Body",
        url: "/safe",
        recipient: Object.new,
        metadata: { a: 1, icon: "/push-icon-coral.png" },
        notification_type: :generic
      ),
      delivery: Object.new
    )

    assert_equal "1", event.id
    assert_equal "Hi there", event.title
    assert_equal "Body", event.body
    assert_equal "/safe", event.url
    assert_equal({ a: 1, icon: "/push-icon-coral.png" }, event.metadata)
    assert_equal "/push-icon-coral.png", event.icon
  end

  def test_blank_title_falls_back_to_locale_default
    event = RecordingStudioNotificationsPush::Event.wrap(
      Notification.new(id: "1", title: "  ")
    )

    assert_equal "Notification", event.title
  end

  def test_stored_title_is_not_replaced_by_locale
    event = RecordingStudioNotificationsPush::Event.wrap(
      Notification.new(id: "1", title: "Jo likes the new heading", notification_type: :generic),
      delivery: Object.new
    )

    assert_equal "Jo likes the new heading", event.title
  end

  def test_drops_protocol_relative_and_javascript_urls
    javascript = RecordingStudioNotificationsPush::Event.wrap(
      Notification.new(id: "1", title: "T", url: "javascript:alert(1)", metadata: { icon: "javascript:alert(1)" })
    )
    protocol_relative = RecordingStudioNotificationsPush::Event.wrap(
      Notification.new(id: "1", title: "T", url: "//evil.example/x", metadata: { icon: "//evil.example/x" })
    )

    assert_nil javascript.url
    assert_nil javascript.icon
    assert_nil protocol_relative.url
    assert_nil protocol_relative.icon
  end

  def test_rejects_unsafe_urls
    event = RecordingStudioNotificationsPush::Event.wrap(
      Notification.new(id: "1", title: "T", url: "javascript:alert(1)")
    )

    assert_nil event.url
  end

  def test_rejects_unsafe_icons
    event = RecordingStudioNotificationsPush::Event.wrap(
      Notification.new(id: "1", title: "T", metadata: { icon: "javascript:alert(1)" })
    )

    assert_nil event.icon
  end

  def test_metadata_is_memoized
    notification = Notification.new(
      id: "1",
      title: "T",
      metadata: { icon: "/push-icon-coral.png" }
    )
    event = RecordingStudioNotificationsPush::Event.wrap(notification)

    assert_same event.metadata, event.metadata
    assert_equal "/push-icon-coral.png", event.icon
  end

  def test_drops_icons_on_hosts_outside_the_allowlist
    with_allowed_hosts(["cdn.example.com"]) do
      event = RecordingStudioNotificationsPush::Event.wrap(
        Notification.new(
          id: "1",
          title: "T",
          metadata: {
            icon: "https://127.0.0.1/push-icon-teal.png",
            image: "https://127.0.0.1/push-icon-teal.png"
          }
        )
      )

      assert_nil event.icon
      assert_nil event.image
    end
  end

  def test_allows_icons_on_allowlisted_https_hosts
    with_allowed_hosts(["cdn.example.com"]) do
      event = RecordingStudioNotificationsPush::Event.wrap(
        Notification.new(
          id: "1",
          title: "T",
          url: "https://cdn.example.com/open",
          metadata: {
            icon: "https://cdn.example.com/push-icon-teal.png",
            image: "https://cdn.example.com/wide.png"
          }
        )
      )

      assert_equal "https://cdn.example.com/open", event.url
      assert_equal "https://cdn.example.com/push-icon-teal.png", event.icon
      assert_equal "https://cdn.example.com/wide.png", event.image
    end
  end

  def test_wrap_returns_the_same_event_when_there_is_no_delivery
    event = RecordingStudioNotificationsPush::Event.wrap(
      Notification.new(id: "1", title: "T", notification_type: :generic),
      delivery: Object.new
    )

    assert_same event, RecordingStudioNotificationsPush::Event.wrap(event)
    assert_equal "T", event.title
  end

  def test_hash_notification_ignores_title_keys_and_freezes_metadata
    event = RecordingStudioNotificationsPush::Event.wrap(
      {
        "id" => "9",
        "title" => "From the hash",
        :body => "Body",
        "url" => "/hash",
        "recipient" => "user-9",
        "metadata" => { "icon" => "/i.png", "tags" => ["a"], "nested" => { "list" => ["b"] } }
      }
    )

    assert_equal "9", event.id
    assert_equal "Notification", event.title
    assert_nil event.body
    assert_equal "/hash", event.url
    assert_equal "user-9", event.recipient
    assert_equal "/i.png", event.icon
    assert_raises(FrozenError) { event.metadata["tags"] << "z" }
    assert_raises(FrozenError) { event.metadata["nested"]["list"] << "c" }
  end

  def test_metadata_that_is_not_a_hash_is_empty
    event = RecordingStudioNotificationsPush::Event.wrap(
      Notification.new(id: "1", title: "T", metadata: 1)
    )

    assert_equal({}, event.metadata)
    assert event.metadata.frozen?
  end

  def test_blank_payload_title_uses_the_recipient_locale
    recipient = Struct.new(:locale).new(:fr)

    with_recipient_locale_catalog do
      event = RecordingStudioNotificationsPush::Event.wrap(
        Notification.new(id: "1", title: "  ", recipient: recipient, notification_type: :generic),
        delivery: Object.new
      )

      assert_equal "Avis", event.title
    end
  end

  def test_unavailable_recipient_locale_uses_the_default_locale
    recipient = Struct.new(:locale).new("de")

    with_recipient_locale_catalog do
      I18n.locale = :fr
      event = RecordingStudioNotificationsPush::Event.wrap(
        Notification.new(id: "1", title: "  ", recipient: recipient, notification_type: :generic),
        delivery: Object.new
      )

      assert_equal "Notification", event.title
    end
  end

  def test_blank_delivery_payload_does_not_read_notification_title_or_body
    notification = Notification.new(
      id: "1",
      title: "Column title",
      body: "Column body",
      notification_type: :event_column_probe,
      recipient: Object.new
    )
    RecordingStudioNotifications.register_delivery_payload_resolver(:event_column_probe) do
      { title: " ", body: " " }
    end

    event = RecordingStudioNotificationsPush::Event.wrap(notification, delivery: Object.new)

    assert_equal "Notification", event.title
    assert_nil event.body
  end

  def test_drops_urls_with_control_characters
    event = RecordingStudioNotificationsPush::Event.wrap(
      Notification.new(id: "1", title: "T", url: "/safe\n", metadata: { icon: "/icon\u0000.png" })
    )

    assert_nil event.url
    assert_nil event.icon
  end

  private

  def with_recipient_locale_catalog
    available = I18n.available_locales
    locale = I18n.locale
    I18n.available_locales = %i[en fr]
    I18n.backend.store_translations(
      :fr,
      recording_studio: { notifications_push: { payloads: { fallback_title: "Avis" } } }
    )
    yield
  ensure
    I18n.available_locales = available
    I18n.locale = locale
  end

  def with_allowed_hosts(hosts)
    configuration = RecordingStudioNotifications.configuration
    original = configuration.allowed_url_hosts
    configuration.allowed_url_hosts = hosts
    yield
  ensure
    configuration.allowed_url_hosts = original
  end
end
