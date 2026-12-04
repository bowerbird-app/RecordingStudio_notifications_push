# frozen_string_literal: true

require "test_helper"

class ServiceWorkerPushTest < ActionDispatch::IntegrationTest
  test "composed service worker embeds the fallback title as JavaScript" do
    get pwa_service_worker_path(format: :js)

    assert_response :success
    assert_includes response.media_type, "javascript"

    body = response.body
    assert_includes body, 'payload.notification?.title || "Notification";'
    assert_includes body, "registration.showNotification"
    refute_includes body, "&quot;"
    refute_includes body, "&amp;"
    refute_includes body, "&lt;"
    refute_includes body, "&gt;"
    refute_includes body, "&apos;"
    refute_includes body, "&#"
  end
end
