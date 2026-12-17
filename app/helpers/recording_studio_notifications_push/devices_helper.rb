# frozen_string_literal: true

module RecordingStudioNotificationsPush
  module DevicesHelper
    def push_t(key, **)
      Copy.t(key, **)
    end

    def push_js_copy
      Copy.js_payload
    end

    def devices_page_heading(slot, text)
      content_for(slot, text.to_s, flush: true)
    end

    def devices_back_href
      if host_route?(:settings_path)
        main_app.settings_path
      elsif @notifications_settings_path.present?
        @notifications_settings_path
      elsif host_route?(:root_path)
        main_app.root_path
      end
    rescue ArgumentError
      nil
    end

    def devices_home_href
      return unless host_route?(:root_path)

      main_app.root_path
    rescue ArgumentError
      nil
    end

    private

    def host_route?(name)
      respond_to?(:main_app, true) && main_app.respond_to?(name)
    end
  end
end
