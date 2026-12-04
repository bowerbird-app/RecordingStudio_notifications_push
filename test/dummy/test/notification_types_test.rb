# frozen_string_literal: true

require "test_helper"
require "recording_studio_notifications/test_helpers"

class NotificationTypesTest < ActiveSupport::TestCase
  include RecordingStudioNotifications::TestHelpers

  test "registered types resolve in English" do
    assert_notification_types_valid(locales: [:en])
  end

  test "push demo copy resolves in French" do
    assert_notification_types_valid(types: :push_demo, locales: [:fr])
  end
end
