# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class PushTestPushTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = User.find_or_create_by!(email: "test-push@example.com") do |record|
      record.password = "Password123!"
      record.password_confirmation = "Password123!"
    end
    sign_in @user

    @installation = RecordingStudioNotificationsPush::Installation.upsert!(
      recipient: @user,
      firebase_installation_id: "fid-for-test-push",
      label: "Test browser"
    )
  end

  test "devices page focuses on enable and registered devices" do
    get "/notifications/push/devices"

    assert_response :success
    assert_includes response.body, "flat-pack-sidebar-layout"
    assert_includes response.body, "flat-pack-page-nav"
    assert_select "h1", text: /Connected devices/, count: 1
    assert_select "nav.flat-pack-page-nav a[href='/notifications/settings']"
    assert_includes response.body, "Connected devices"
    assert_includes response.body, "Your connected devices that can receive notifications"
    refute_includes response.body, "Browsers and phones that get push alerts"
    refute_includes response.body, "Push Notifications"
    refute_includes response.body, "Get notifications on your devices"
    assert_includes response.body, "<title>Connected devices</title>"
    assert_includes response.body, "Manage notifications"
    assert_includes response.body, 'href="/notifications/settings"'
    assert_includes response.body, "Test browser"
    assert_includes response.body, 'data-turbo-method="delete"'
    refute_includes response.body, "Active browsers and devices"
    refute_includes response.body, "No devices yet"
    refute_includes response.body, "Not getting alerts?"
    refute_includes response.body, "push-notification-help-modal"
    refute_includes response.body, "Not receiving push notifications?"
    refute_includes response.body, "Show a local notification"
    refute_includes response.body, "Send a test push"

    if firebase_ready_for_browser?
      assert_includes response.body, "Enable on this browser"
      assert_includes response.body, 'data-recording-studio-notifications-push--push-devices-target="enablePanel"'
    else
      assert_includes response.body, "Firebase is not configured yet"
      assert_includes response.body, "bg-[var(--alert-warning-background-color)]"
      refute_includes response.body, "Register this id"
      refute_includes response.body, "Paste a FID"
      refute_includes response.body, "paste a Firebase installation id"
      refute_includes response.body, 'data-recording-studio-notifications-push--push-devices-target="manualFid"'
      refute_includes response.body, "registerManualFid"
    end
  end

  test "removing a device redirects back to the devices page" do
    delete "/notifications/push/devices/#{@installation.id}"

    assert_redirected_to "/notifications/push/devices"
    follow_redirect!
    assert_response :success
    refute_includes response.body, "Test browser"
    assert @installation.reload.disabled_at.present?
  end

  test "test push answers with a JSON verdict for this account's device" do
    post "/notifications/push/installations/#{@installation.id}/test_push",
         headers: { "Accept" => "application/json" }

    assert_includes [200, 502], response.status
    payload = JSON.parse(response.body)
    assert_includes payload.keys, "accepted"
    assert_equal response.status == 200, payload["accepted"]
    assert payload["error"].present? unless payload["accepted"]
  end

  test "test push does not reach another account's device" do
    other = User.find_or_create_by!(email: "other-push@example.com") do |record|
      record.password = "Password123!"
      record.password_confirmation = "Password123!"
    end
    other_installation = RecordingStudioNotificationsPush::Installation.upsert!(
      recipient: other,
      firebase_installation_id: "fid-other-account",
      label: "Other browser"
    )

    post "/notifications/push/installations/#{other_installation.id}/test_push",
         headers: { "Accept" => "application/json" }

    assert_response :not_found
  end

  test "test push does not reach a disabled device" do
    @installation.disable!(reason: "test")

    post "/notifications/push/installations/#{@installation.id}/test_push",
         headers: { "Accept" => "application/json" }

    assert_response :not_found
  end

  private

  def firebase_ready_for_browser?
    config = RecordingStudioNotificationsPush.configuration
    web = config.firebase_web_config || {}
    required = %i[apiKey appId projectId messagingSenderId]

    required.all? { |key| web[key].present? || web[key.to_s].present? } &&
      config.vapid_public_key.present?
  end
end
