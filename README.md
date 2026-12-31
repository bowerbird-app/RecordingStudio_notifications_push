# RecordingStudioNotificationsPush

`recording_studio_notifications_push` is the Firebase Cloud Messaging (FCM)
channel for
[`recording_studio_notifications`](https://github.com/bowerbird-app/RecordingStudio_notifications).
It is a standalone Rails engine under `RecordingStudioNotificationsPush`.

The parent notifications engine owns notification records, preferences,
background delivery, retries, and delivery status. This gem:

- registers a `:push` channel adapter
- stores **device installations** in one ActiveRecord table (not a recordable)
- sends FCM HTTP v1 messages with a service-account OAuth token
- exposes a Flatpack devices page. Engine screens include
  `RecordingStudio::ControllerLayout` and default to Recording Studio's
  Default Layout when the host does not set a layout. A PWA service-worker
  extension is registered when that gem is present.

This channel implements grouped delivery through `FcmAdapter#deliver_rollup`.
A group of one uses the same single-send path as `#deliver`. A group of two
or more sends one summary push that opens the Notifications inbox.

## Installation

Runtime dependencies, from the versions this gem is tested with:

- `recording_studio` `>= 7.3.0`, `< 8.0`
- `recording_studio_notifications` `>= 0.23.0`, `< 2.0`
- `recording_studio_metrics` `>= 0.9.0`, `< 2.0`
- `flat_pack` `>= 0.1.0`, `< 2.0`
- `rails` `>= 8.1.0`, `< 9.0`

Admin is optional. When it is loaded, staff metrics use Admin `>= 2.16.0`,
`< 3.0` (`access_recording_resolver`).

```ruby
gem "recording_studio_notifications"
gem "recording_studio_notifications_push"
# Optional but recommended for installable web apps:
gem "recording_studio_pwa"
```

```bash
bundle install
bin/rails generate recording_studio_notifications:install
bin/rails generate recording_studio_notifications_push:install
bin/rails generate recording_studio_notifications_push:migrations
bin/rails db:migrate
```

Mount the engines:

```ruby
mount RecordingStudioNotifications::Engine, at: "/notifications"
mount RecordingStudioNotificationsPush::Engine, at: "/notifications/push"

# Host PWA chrome (from recording_studio_pwa)
get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
```

During Rails preparation this engine registers:

```ruby
RecordingStudioNotifications.register_channel(
  :push,
  RecordingStudioNotificationsPush.adapter
)
```

When `RecordingStudioPwa` is present it also registers the service-worker
extension partial
`recording_studio_notifications_push/service_worker_push`.

## Configuration

Firebase values are resolved when they are read: Rails credentials under
`firebase:` first, then matching `FIREBASE_*` environment variables. Hosts can
still override any key in `RecordingStudioNotificationsPush.configure`.

ENV-only hosts keep working. `service_account_json` /
`FIREBASE_SERVICE_ACCOUNT_JSON` is required only for sending. Browser
registration uses the web keys and VAPID public key.

Edit credentials:

```bash
bin/rails credentials:edit
```

```yaml
firebase:
  api_key: your-web-api-key
  app_id: your-web-app-id
  auth_domain: your-project.firebaseapp.com
  messaging_sender_id: "123456789"
  project_id: your-project
  storage_bucket: your-project.appspot.com
  vapid_public_key: your-web-push-certificate-key
  # Required only to send (nested hash or a JSON string):
  service_account_json:
    type: service_account
    project_id: your-project
    client_email: firebase-adminsdk@your-project.iam.gserviceaccount.com
    private_key: "-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----\n"
```

Matching ENV names:

| Credential | ENV | Purpose |
|---|---|---|
| `firebase.api_key` | `FIREBASE_API_KEY` | Firebase web config |
| `firebase.app_id` | `FIREBASE_APP_ID` | Firebase web config |
| `firebase.auth_domain` | `FIREBASE_AUTH_DOMAIN` | Firebase web config |
| `firebase.messaging_sender_id` | `FIREBASE_MESSAGING_SENDER_ID` | Firebase web config |
| `firebase.project_id` | `FIREBASE_PROJECT_ID` | Web config + FCM v1 project |
| `firebase.storage_bucket` | `FIREBASE_STORAGE_BUCKET` | Firebase web config |
| `firebase.vapid_public_key` | `FIREBASE_VAPID_PUBLIC_KEY` | Web Push certificate key |
| `firebase.service_account_json` | `FIREBASE_SERVICE_ACCOUNT_JSON` | Server OAuth for FCM sends |

```ruby
RecordingStudioNotificationsPush.configure do |config|
  config.channel = :push
  # Optional overrides. Defaults are credentials.dig(:firebase, ...) || ENV[...].
  # config.firebase_service_account_json =
  #   Rails.application.credentials.dig(:firebase, :service_account_json) ||
  #     ENV.fetch("FIREBASE_SERVICE_ACCOUNT_JSON", nil)
end
```

`FIREBASE_SERVICE_ACCOUNT_JSON` (and `firebase.service_account_json`) may be
unset while developing UI. Delivery raises
`RecordingStudioNotificationsPush::DeliveryError` when a send is attempted
without it.

## Parent notification setup

```ruby
RecordingStudioNotifications.register_notification_type(
  :page_comment,
  label_key: "notifications.types.page_comment.label",
  title_key: "notifications.page_comment.title",
  body_key: "notifications.page_comment.body",
  trigger_key: "notifications.page_comment.trigger",
  params: %i[name],
  sample_params: { name: "Ada" },
  default_channels: %i[in_app push],
  available_channels: %i[in_app email push]
)

RecordingStudioNotifications.notify(
  notification_type: :page_comment,
  recipient: user,
  params: { name: page.title },
  url: page_url(page)
)
```

Put the title, body, and trigger strings in the host locale file. The
registration defines that copy. `notify` passes the declared params.
Passing `title_key` or `body_key` raises `ArgumentError`. Notifications
copies the keys from the type onto the row and renders them later.
`params` may be an empty array. `sample_params` must include every
declared param. `trigger_key` is a "Sent when..." sentence.

Hosts that have not run Notifications migration `20261203010000` still need
it before boot. It deletes notification, delivery, and reply rows.
Preference rows and push installation rows stay.

## Device registration

Authenticated users visit `/notifications/push/devices` to enable the current
browser. The screen is titled Connected devices. Title and subtitle go to the
layout through `content_for`, matching Notifications settings. It uses
`recording_studio_layout` (this gem's `configuration.layout`, then Recording
Studio's layout, then Default Layout). When Flatpack page nav is available,
the screen registers back (host settings, then notification settings, then
home) and a home close. When Firebase web config is missing,
the page shows a warning Alert and keeps Manage notifications. It does not
accept a pasted installation id. It does not send a test push from the page.
When Firebase is ready, the Stimulus controller reads web config from the
page, requests notification permission, obtains a token via Firebase
Messaging (importmap pins), and POSTs an installation JSON record.

Installations are keyed by polymorphic recipient + `firebase_installation_id`
(FID-first targeting). `legacy_fcm_token` is optional for older clients.

## Internationalization

The engine ships English defaults in `config/locales/en.yml` under
`recording_studio.notifications_push.*` and adds that file to the host I18n
load path. The devices screen, flashes, default test-push payload, fallback
banner title, and Stimulus strings resolve those keys at request time.

Other languages are the host's job. Copy the same keys into
`config/locales/<locale>.yml` and list that locale in
`config.i18n.available_locales`. A host key with the same name overrides the
English default. The dummy app's `test/dummy/config/locales/fr.yml` is a
complete French override you can copy.

`RecordingStudio_Internationalization` is optional and a host dependency. This
gem does not declare it. Hosts that want a language selector add that gem
themselves.

Push renders each notice in the recipient's language.
`FcmAdapter#deliver` runs inside
`RecordingStudioNotifications.with_recipient_locale`. Title and body come
from `delivery_payload_for`. A blank title uses
`recording_studio.notifications_push.payloads.fallback_title` in that same
locale. When `recipient.locale` is missing from `I18n.available_locales`,
the locale is `I18n.default_locale`.

`FcmAdapter#deliver_rollup` uses the same locale helper. A group of two or
more uses `payloads.rollup_title` and `payloads.rollup_body`, which
pluralize on `%{count}`.

Device labels you store stay as written. Browser labels generated from a
user agent follow the locale of that request.

JavaScript has no hard-coded English. The devices Stimulus controller reads
copy from a `copy` value rendered from I18n (the same idea as Flatpack's
`data-fp-copy` on `<html>`). `TestPush` `title:` / `body:` arguments still win
over locale defaults, including `nil`.

## Development Gemfile pins

Parent gems are not on RubyGems. Resolve them from these GitHub tags:

```ruby
gem "recording_studio", "~> 7.17", github: "bowerbird-app/RecordingStudio", tag: "v7.17.0"
gem "recording_studio_accessible", "~> 0.71", github: "bowerbird-app/RecordingStudio_accessible", tag: "v0.71.0"
gem "recording_studio_admin", "~> 2.35",
    github: "bowerbird-app/RecordingStudio_admin", tag: "v2.35.0", require: false
gem "recording_studio_orderable", "~> 0.13",
    github: "bowerbird-app/RecordingStudio_orderable", tag: "v0.13.0", require: false
gem "recording_studio_logs", "~> 0.10", github: "bowerbird-app/RecordingStudio_logs", tag: "v0.10.0", require: false
gem "recording_studio_trashable", "~> 1.4",
    github: "bowerbird-app/RecordingStudio_trashable",
    tag: "v1.4.0",
    require: false
gem "recording_studio_notifications", "~> 0.33",
    github: "bowerbird-app/RecordingStudio_notifications",
    tag: "v0.33.0"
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
gem "recording_studio_notifications_email", "~> 0.9",
    github: "bowerbird-app/RecordingStudio_notifications_email",
    tag: "v0.9.0"
gem "recording_studio_pwa", "~> 0.14",
    github: "bowerbird-app/RecordingStudio_PWA",
    tag: "v0.14.0"
gem "recording_studio_metrics", "~> 0.12", github: "bowerbird-app/RecordingStudio_metrics", tag: "v0.12.0"
gem "flat_pack", "~> 0.5", github: "bowerbird-app/flatpack", tag: "v0.5.42"
```

## Operations metrics

This gem registers site-wide push device metrics. The host exposes them once:

```ruby
RecordingStudioMetrics::Api.register!(api: :operations)
```

| Method | Path |
|---|---|
| `GET` | `/recording_studio_api/apis/operations/v1/metrics` |
| `GET` | `/recording_studio_api/apis/operations/v1/metrics/push_devices/by_platform` |
| `GET` | `/recording_studio_api/apis/operations/v1/metrics/push_devices/active` |
| `GET` | `/recording_studio_api/apis/operations/v1/metrics/push_devices/new_over_time` |

Staff with view access on the admin root can read them. When
`RecordingStudioAccessible.configuration.admin_root_resolver` is set, push
asks `RecordingStudioAccessible.admin_root`. Otherwise it calls Admin's
`access_recording_resolver`. A raising access resolver propagates. A public
token or a non-admin operations token is denied. `active` uses the existing `Installation.active`
scope (`disabled_at` nil). `by_platform` groups the `platform` column.
`new_over_time` is a `created_at` series. It takes `from`, `to`, and
`interval` (`day`, `week`, `month`, `year`). `by_platform` and `active`
do not take those arguments.

Recording Studio MCP `0.17` lists one tool per metric that discovery
exposes. This gem does not register those tools. An operations client that
passes `RecordingStudioNotificationsPush::Api::Access.can_view?` sees
`push_devices-by_platform`, `push_devices-active`, and
`push_devices-new_over_time`. Only the timeseries tool takes `from`, `to`,
and `interval`. A client that fails the check does not see the tools.

This gem does not call `RecordingStudioMetrics::Api.register!`.

## Dummy credentials

Dummy credentials (`test/dummy/config/credentials.yml.enc`) are encrypted with
the shared RecordingStudio_* development master key. Set `RAILS_MASTER_KEY` or
put that key in `test/dummy/config/master.key` (gitignored). Keep the encrypted
file; do not generate a per-repo dummy key.

## Cloud Agent boot

Cloud Agent Builds run `.cursor/install.sh`, then `.cursor/fetch-skills.sh`.
The install hook provisions a cold image. On a warm snapshot it skips apt,
ruby-build, db:prepare, and tailwind when Ruby, bundle, and Postgres are
already usable. If `RAILS_MASTER_KEY` is set, `install.sh` writes gitignored
`test/dummy/config/master.key` so dummy credentials decrypt. Fetch-skills always
runs last. `.cursor/start.sh` starts PostgreSQL on each boot. Rebuild with Draft
off to load a new pack. See
[Cursor skills in Cloud Agents](docs/cursor-skills.md).

## License

MIT
