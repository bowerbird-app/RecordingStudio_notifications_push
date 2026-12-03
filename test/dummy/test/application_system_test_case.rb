# frozen_string_literal: true

require "test_helper"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ] do |options|
    options.add_argument("--no-sandbox")
    options.add_argument("--disable-dev-shm-usage")
    options.add_argument("--force-color-profile=srgb")

    binary = ENV["CHROME_BIN"].presence
    binary ||= %w[/usr/bin/google-chrome /usr/bin/google-chrome-stable /usr/local/bin/google-chrome].find { |path| File.exist?(path) }
    options.binary = binary if binary
  end
end

# Chrome 158 rejects Storage.clearDataForOrigin origin "*". Capybara 3.40.0
# still sends it from ChromeDriver#reset!, so the next system test inherits a
# broken session. Delete this once Capybara ships the fix for
# https://github.com/teamcapybara/capybara/issues/2865
module ChromeStorageReset
  private

  def execute_cdp(cmd, params = {})
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError
    raise unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")
    origin = Capybara.current_session.server&.base_url
    return unless origin && params[:storageTypes].to_s.include?("local_storage")

    super(cmd, origin: origin, storageTypes: "local_storage")
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeStorageReset)
