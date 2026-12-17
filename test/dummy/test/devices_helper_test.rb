# frozen_string_literal: true

require "test_helper"

class DevicesHelperTest < ActionView::TestCase
  tests RecordingStudioNotificationsPush::DevicesHelper

  test "devices_page_heading writes flushed layout slots" do
    devices_page_heading :title, "Connected devices"
    devices_page_heading :subtitle, "Your connected devices that can receive notifications"

    assert_equal "Connected devices", content_for(:title)
    assert_equal "Your connected devices that can receive notifications", content_for(:subtitle)
  end

  test "devices_back_href prefers the host settings path" do
    host = Object.new
    def host.settings_path
      "/host-settings"
    end
    def host.root_path
      "/"
    end

    stub(:main_app, host) do
      @notifications_settings_path = "/notifications/settings"

      assert_equal "/host-settings", devices_back_href
    end
  end

  test "devices_back_href uses notifications settings when the host has no settings path" do
    host = Object.new
    def host.root_path
      "/"
    end

    stub(:main_app, host) do
      @notifications_settings_path = "/notifications/settings"

      assert_equal "/notifications/settings", devices_back_href
    end
  end

  test "devices_back_href falls back to the host root" do
    host = Object.new
    def host.root_path
      "/"
    end

    stub(:main_app, host) do
      @notifications_settings_path = nil

      assert_equal "/", devices_back_href
    end
  end

  test "devices_home_href is the host root" do
    host = Object.new
    def host.root_path
      "/"
    end

    stub(:main_app, host) do
      assert_equal "/", devices_home_href
    end
  end
end
