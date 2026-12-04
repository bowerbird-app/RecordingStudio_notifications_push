# frozen_string_literal: true

require "test_helper"
require "recording_studio_notifications/test_helpers"

class NotificationTypesTest < Minitest::Test
  include RecordingStudioNotifications::TestHelpers

  def test_registered_types_resolve_in_english
    load_notifications_english_locales
    assert_notification_types_valid(locales: [:en])
  end

  private

  def load_notifications_english_locales
    spec = Gem.loaded_specs.fetch("recording_studio_notifications")
    paths = Dir[File.join(spec.full_gem_path, "config/locales/**/*.{yml,yaml}")]
    flunk("recording_studio_notifications shipped no locale files") if paths.empty?

    I18n.load_path |= paths
    I18n.backend.reload!
  end
end
