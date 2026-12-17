# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class PushDevicesPageTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "push devices page registers the host PWA service worker from the mounted engine" do
    user = User.find_or_create_by!(email: "push-sw-test@example.com") do |record|
      record.password = "Password123!"
      record.password_confirmation = "Password123!"
    end
    sign_in user

    get "/notifications/push/devices"

    assert_response :success
    assert_includes response.body, "flat-pack-sidebar-layout"
    refute_includes response.body, 'data-recording-studio-default-layout="true"'
    assert_includes response.body, "flat-pack-page-nav"
    assert_select "h1", text: /Connected devices/, count: 1
    refute_includes response.body, "recording_studio_notifications_push/blank"
    assert_includes response.body, "Connected devices"
    assert_includes response.body, "Your connected devices that can receive notifications"
    refute_includes response.body, "Push Notifications"
    assert_includes response.body, "<title>Connected devices</title>"
    assert_select "nav.flat-pack-page-nav a[href='/notifications/settings']"
    assert_select "nav.flat-pack-page-nav a[aria-label='Close']", count: 0
    assert_select "nav.flat-pack-page-nav a[href='/']", count: 0
    refute_includes css_select("nav.flat-pack-page-nav").to_s, "x-mark"
    assert_includes response.body, "navigator.serviceWorker"
    assert_includes response.body, "/service-worker.js"
    refute_includes response.body, "PWA service worker route is not mounted"
    refute_includes response.body, "unregister-url-template"
    refute_includes response.body, "Send a test push"
    refute_includes response.body, "Show a local notification"
  end

  test "push devices page has no notification help modal" do
    user = User.find_or_create_by!(email: "push-help-test@example.com") do |record|
      record.password = "Password123!"
      record.password_confirmation = "Password123!"
    end
    sign_in user

    get "/notifications/push/devices"

    assert_response :success
    refute_includes response.body, "Not getting alerts?"
    refute_includes response.body, "push-notification-help-modal"
    refute_includes response.body, "Not receiving push notifications?"
    refute_includes response.body, "helpOsSteps"
    refute_includes response.body, "helpSiteSteps"
  end

  test "unconfigured devices page warns without a Firebase installation id field" do
    user = User.find_or_create_by!(email: "push-unconfigured-test@example.com") do |record|
      record.password = "Password123!"
      record.password_confirmation = "Password123!"
    end
    sign_in user

    get "/notifications/push/devices"

    assert_response :success
    assert_includes response.body, "Manage notifications"
    refute_includes response.body, "Not getting alerts?"
    refute_includes response.body, "Register this id"
    refute_includes response.body, "Paste a FID"
    refute_includes response.body, "paste a Firebase installation id"
    refute_includes response.body, 'data-recording-studio-notifications-push--push-devices-target="manualFid"'
    refute_includes response.body, "registerManualFid"

    config = RecordingStudioNotificationsPush.configuration
    web = config.firebase_web_config || {}
    required = %i[apiKey appId projectId messagingSenderId]
    firebase_ready = required.all? { |key| web[key].present? || web[key.to_s].present? } &&
      config.vapid_public_key.present?

    if firebase_ready
      assert_includes response.body, "Enable on this browser"
    else
      assert_includes response.body, "Firebase is not configured yet"
      assert_includes response.body, "bg-[var(--alert-warning-background-color)]"
      refute_includes response.body, "bg-[var(--alert-info-background-color)]"
    end
  end

  test "configured devices page renders the hidden status target" do
    user = User.find_or_create_by!(email: "push-firebase-ready-test@example.com") do |record|
      record.password = "Password123!"
      record.password_confirmation = "Password123!"
    end
    sign_in user

    config = RecordingStudioNotificationsPush.configuration
    web = {
      apiKey: "test-api-key",
      appId: "1:1:web:test",
      projectId: "demo-project",
      messagingSenderId: "1"
    }

    config.stub(:firebase_web_config, web) do
      config.stub(:vapid_public_key, "test-vapid-public-key") do
        get "/notifications/push/devices"
      end
    end

    assert_response :success
    assert_includes response.body, 'data-recording-studio-notifications-push--push-devices-target="status"'
    assert_includes response.body, "Quiet for now."
    assert_includes response.body, "Enable on this browser"
    refute_includes response.body, "Firebase is not configured yet"
  end

  test "rendered head registers the service worker and the manifest" do
    user = User.find_or_create_by!(email: "push-head-test@example.com") do |record|
      record.password = "Password123!"
      record.password_confirmation = "Password123!"
    end
    sign_in user

    get "/notifications/push/devices"

    assert_response :success
    assert_includes response.body, 'rel="manifest"'
    assert_includes response.body, "/manifest.json"
    assert_includes response.body, "RecordingStudioPwa.serviceWorkerReady"
    assert_includes response.body, 'register("/service-worker.js")'
  end

  test "return_to does not re-introduce a devices page close button" do
    user = User.find_or_create_by!(email: "push-return-to-test@example.com") do |record|
      record.password = "Password123!"
      record.password_confirmation = "Password123!"
    end
    sign_in user

    get "/notifications/push/devices?return_to=%2F"

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href='/notifications/settings']"
    assert_select "nav.flat-pack-page-nav a[aria-label='Close']", count: 0
    assert_select "nav.flat-pack-page-nav a[href='/']", count: 0
    refute_includes css_select("nav.flat-pack-page-nav").to_s, "x-mark"
  end
end
