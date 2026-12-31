# frozen_string_literal: true

source "https://rubygems.org"

# Specify your gem's dependencies in recording_studio_notifications_push.gemspec
gemspec

# Parent gems are not published to RubyGems; resolve from GitHub.
gem "recording_studio", "~> 7.17", github: "bowerbird-app/RecordingStudio", tag: "v7.17.0"
gem "recording_studio_metrics", "~> 0.12", github: "bowerbird-app/RecordingStudio_metrics", tag: "v0.12.0"
gem "recording_studio_notifications", "~> 0.33",
    github: "bowerbird-app/RecordingStudio_notifications",
    tag: "v0.33.0"

email_path = ENV.fetch("RECORDING_STUDIO_NOTIFICATIONS_EMAIL_PATH", nil)
if email_path && !email_path.strip.empty?
  gem "recording_studio_notifications_email", path: email_path
else
  gem "recording_studio_notifications_email", "~> 0.9",
      github: "bowerbird-app/RecordingStudio_notifications_email",
      tag: "v0.9.0"
end

gem "flat_pack", "~> 0.5", github: "bowerbird-app/flatpack", tag: "v0.5.42"
gem "recording_studio_accessible", "~> 0.71",
    github: "bowerbird-app/RecordingStudio_accessible",
    tag: "v0.71.0"
gem "recording_studio_admin", "~> 2.35",
    github: "bowerbird-app/RecordingStudio_admin",
    tag: "v2.35.0",
    require: false
gem "recording_studio_logs", "~> 0.10",
    github: "bowerbird-app/RecordingStudio_logs",
    tag: "v0.10.0",
    require: false
# Admin 2.34+ requires Orderable. Keep the engine off this bundle, matching Admin.
gem "recording_studio_orderable", "~> 0.13",
    github: "bowerbird-app/RecordingStudio_orderable",
    tag: "v0.13.0",
    require: false
gem "recording_studio_pwa", "~> 0.14",
    github: "bowerbird-app/RecordingStudio_PWA",
    tag: "v0.14.0"
# Accessible needs trashable query helpers only (not the full engine).
gem "recording_studio_trashable", "~> 1.4",
    github: "bowerbird-app/RecordingStudio_trashable",
    tag: "v1.4.0",
    require: false
# Notifications needs API. API needs Moveable, and Moveable needs Icons.
# require: false keeps those engines off this bundle, matching the dummy.
gem "recording_studio_api", "~> 1.34",
    github: "bowerbird-app/RecordingStudio_api",
    tag: "v1.34.0",
    require: false
gem "recording_studio_icons", "~> 0.6",
    github: "bowerbird-app/RecordingStudio_icons",
    tag: "v0.6.0",
    require: false
gem "recording_studio_moveable", "~> 6.2",
    github: "bowerbird-app/RecordingStudio_moveable",
    tag: "v6.2.0",
    require: false

gem "view_component", "4.20.0"

gem "devise"
gem "puma"
gem "sprockets-rails"

group :development, :test do
  gem "debug"
  gem "minitest-mock"
  gem "simplecov", require: false
end

group :development do
  gem "rubocop", require: false
  gem "rubocop-rails", require: false
end
