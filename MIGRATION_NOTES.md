# Migration notes

## 0.13.0

### Host app steps

1. Bump to `0.13.0`. No migration. Notifications' channel contract is
   unchanged.
2. Hosts that enable grouped delivery, including Featured In, need this pin
   so `:push` can stay on a grouped type. A group of one still uses the
   single-send path. A group of two or more sends one summary push that
   opens the Notifications inbox.
3. If every installation fails or is disabled, the adapter raises
   `DeliveryError`. Notifications retries that rollup with no attempt limit.

## 0.12.5

### Host app steps

1. Bump to `0.12.5`. No migration. Device tokens, retry, and who receives a
   push stay the same.
2. Redeploy so the connected devices page registers back without a close
   button. Hosts that override the devices show view should register
   `flat_pack_page_nav` with `nav.with_back` only if they want the same
   chrome. `devices_home_href` still exists for hosts that call it.

## 0.12.4

### Host app steps

1. Bump to `0.12.4`. No migration. Device tokens, retry, and who receives a
   push stay the same.
2. Redeploy so the connected devices page uses a single title and page nav.
   Hosts that already use Recording Studio Default Layout pick this up.
   Hosts with a custom layout should render `content_for(:title)` /
   `content_for(:subtitle)` and `flat_pack_page_nav_tag` the way Default
   Layout does.

## 0.12.3

### Host app steps

1. Bump to `0.12.3`. No migration. Device tokens, retry, and who receives a
   push stay the same.
2. Redeploy so the connected devices page can render when Firebase web config
   and a VAPID public key are set. Hosts that override the devices show view
   must pass non-blank `text:` to `FlatPack::Text::Component`.

## 0.12.2

### Host app steps

1. Bump to `0.12.2`. No migration. Device tokens, retry, and who receives a
   push stay the same.
2. Deploy so the host service worker is served from this version. The push
   extension embeds the fallback title as a JavaScript string. Browsers can
   install the worker and show the OS banner.

## 0.12.1

### Host app steps

1. Bump to `0.12.1`. This gem adds no migration. Device tokens, retry, and who
   receives a push stay the same.
2. The runtime dependency stays `recording_studio_notifications`
   `>= 0.23.0`, `< 2.0`. This gem's adapter does not call `register` or
   `notify`.
3. When you install Notifications `0.25.0`, move `title_key`, `body_key`,
   and `trigger_key` onto `register`. Declare `params` (an empty array is
   valid) and `sample_params` that cover every param. Delete `title_key:`
   and `body_key:` from `notify`, `notify_each`, and `notify_fan_out`.
   Delete `config.strict_registration` if you set it. Notifications `0.25.0`
   has no migration for that change.

## 0.12.0

### Host app steps

1. Bump to `0.12.0`. This gem adds no migration. Device tokens, retry, and who
   receives a push stay the same.
2. Install `recording_studio_notifications` `>= 0.23.0`, `< 2.0`.
3. Run Notifications migration `20261203010000`. It deletes every notification,
   delivery, and reply row, then replaces `title` and `body` with `title_key`,
   `body_key`, and `params`. Preference rows stay. Push installation rows stay.
   `down` is irreversible.
4. Replace `register(..., label:)` with `label_key:` (a full I18n key). Replace
   `notify` / `notify_each` / `notify_fan_out` arguments `title:` and `body:`
   with `title_key:`, `body_key:`, and `params:`.
5. Push renders with `with_recipient_locale`. Set `recipient.locale` to a value
   in `I18n.available_locales` when the person should get that language.
   Anything else uses `I18n.default_locale`.

## 0.11.0

### Host app steps

1. Bump to `0.11.0`. No migration in this gem. Device tokens, retry, and who
   receives a push stay the same.
2. Hosts MUST run the Recording Studio 7.4, 7.5 and 7.7 migrations if they
   have not.
3. flat_pack 0.2.0 is supported; hosts moving to 0.2 must remove the manual
   `flat_pack/heroicons` importmap pin and any `flat-pack--icon` controller
   registration.

## 0.10.0

### Host app steps

1. Bump to `0.10.0`. No migration in this gem. Device tokens, retry, and who
   receives a push stay the same.
2. Requires `recording_studio` `>= 7.3.0`, `< 8.0`,
   `recording_studio_notifications` `>= 0.19.0`, `< 2.0`,
   `recording_studio_metrics` `>= 0.9.0`, `< 2.0`,
   `flat_pack` `>= 0.1.0`, `< 2.0`, and `rails` `>= 8.1.0`, `< 9.0`.
3. Admin 2.16 removed `site_admin_recording_resolver`. Push reads
   `RecordingStudioAccessible.admin_root` when `admin_root_resolver` is set.
   Otherwise it calls Admin's `access_recording_resolver`.

## 0.9.1

### Host app steps

1. Bump to `0.9.1`. No migration in this gem. Device tokens, retry, and who
   receives a push stay the same.
2. Set `RecordingStudioAccessible.configuration.admin_root_resolver` to the
   admin root. Admin 2.15.0 removed `site_admin_recording_resolver`. Push
   reads `RecordingStudioAccessible.admin_root` when that resolver is set.
3. When `admin_root_resolver` is unset, push still uses Admin's
   `access_recording_resolver`. A raising access resolver still propagates.
4. Run core migration `add_recording_studio_events_timeline_index` if
   `index_rs_events_on_timeline` is missing. This gem does not ship it.

## 0.9.0

### Host app steps

1. Bump to `0.9.0`. No migration in this gem. Requires `recording_studio`
   `>= 7.0`, `< 8.0`, `recording_studio_notifications` `>= 0.18.0`, `< 1.0`,
   and `recording_studio_metrics` `>= 0.9.0`, `< 1.0`.
2. Recording Studio 7 stores `root_recording_id` on events. Run core migration
   `add_root_recording_id_to_recording_studio_events` if that column is missing.
3. `root_recording_for` only finds a root. Create one with
   `RecordingStudio.create_root_recording!(recordable, actor:)`.
4. Set `config.authorize_write` and pass an actor on writes. Do not set
   `allow_unauthorized_writes`.

## 0.8.4

### Host app steps

1. Bump to `0.8.4`. No schema change. Requires `recording_studio` `>= 6.1.0`, `< 8.0`.

## 0.8.3

### Host app steps

1. Bump to `0.8.3`. No schema change.
2. Re-run `bin/rails generate recording_studio_notifications_push:migrations`
   only if the installations migration is not in the host app yet. An existing
   copy is skipped. Each new file the generator copies gets its own timestamp.

## 0.8.2

### Host app steps

1. Bump to `0.8.2`. No schema change. Requires `flat_pack` `>= 0.1.341`, `< 1.0`
   and `recording_studio` `~> 6.0`, `>= 6.1.0`.

## 0.8.1

### Host app steps

1. Bump to `0.8.1`. No schema change. Requires `flat_pack` `>= 0.1.341`, `< 0.2`.
2. Pin FlatPack tag `v0.1.341`. Dummy hosts that pin Cache and Root Switchable
   can move to `v0.6.2` and `v0.11.4`. Metrics `v0.7.2`, Trashable `v0.12.2`,
   notifications email `v0.5.1` if you use those pins.
3. Optional: set `RecordingStudioNotificationsPush.configuration.layout`.
   `nil` uses `RecordingStudio.configuration.layout`, then Default Layout.
4. `POST /installations/:id/test_push` stays API-only. The devices page does
   not offer a send-test control.

## 0.8.0

### Host app steps

1. Bump to `0.8.0`. Breaking. No schema change.
2. Replace `RecordingStudioNotificationsPush::Adapters::FcmAdapter` and
   `RecordingStudioNotificationsPush::Channels::FcmAdapter` with
   `RecordingStudioNotificationsPush::FcmAdapter`. Those aliases are gone.

## 0.7.0

### Host app steps

1. Bump to `0.7.0`. No schema change. Requires `flat_pack` `>= 0.1.335`, `< 0.2`.
2. Pin FlatPack tag `v0.1.335`.
3. Pin PWA tag `v0.7.0` with `>= 0.7.0`, `< 0.8`.
4. Device lists can pass `title:` and `subtitle:` to `FlatPack::List::Item`.
5. Sidebar headers can pass `version:` instead of drawing a badge.

## 0.6.6

### Host app steps

1. Bump to `0.6.6`. Requires `recording_studio_notifications` `>= 0.14.7`.
   No schema change. Pin tag `v0.14.7` until the gem is on RubyGems.
2. Click and icon URLs rely on `UrlSafety` for control characters. Delete any
   host copy of the old local character check.
3. Set `config.action_mailer.default_url_options` to an `https` host. The open
   link is `RecordingStudioNotifications.notification_url`. The service worker
   still reads `data.url`. A missing host no longer fails the send; the open
   link is left unset. Any other `ArgumentError` from `notification_url` is
   raised.

## 0.6.5

### Host app steps

1. Bump to `0.6.5`. Requires Recording Studio `>= 6.1.0`, `< 7`. No schema change.
2. Pin PWA `v0.6.1`. Dummy also pins Root Switchable `v0.11.3` and
   Internationalization `v0.2.0`.
3. Leave `view_component` at `4.20.0`.
4. Delete PWA `api_key`, `enable_feature_x`, and `timeout` if a host copied the
   old template initializer. Delete Internationalization `hooks.extend_model`
   and `hooks.extend_controller` if a host set them.

## 0.6.2

### Host app steps

1. Bump to `0.6.2`. Requires `recording_studio_notifications` `>= 0.14.0`.
   No schema change.
2. Icon URLs outside the allowlist are dropped. Keep a same-origin path, or
   an absolute `http`/`https` host in `allowed_url_hosts`.
3. FCM `webpush.fcm_options.link` is sent only for absolute `https` URLs.
   Relative links stay in the data payload.

## 0.6.0

### Host app steps

1. Bump to `0.6.0`. No schema change.
2. A broken `config/recording_studio_notifications_push.yml` stops boot. Delete
   the file if you do not use it. A missing file still boots.
3. A raising admin recording resolver is no longer treated as "not allowed".
   Fix the resolver. `can_view?` lets that error surface.

## 0.5.4

### Host app steps

1. Bump to `0.5.4`. Requires Recording Studio `>= 6.1.0`. Stay on `0.5.3` until
   the host is on Recording Studio 6.1 or newer. No schema or push-delivery
   changes.
2. Pin PWA at tag `v0.5.0` and notifications email at tag `v0.4.0`. Dummy and
   development pins in this repository also use core `v6.3.0`, FlatPack
   `v0.1.329`, notifications `v0.14.1`, Accessible `v0.24.0`, Trashable
   `v0.12.0`, Metrics `v0.7.0`, Cache `v0.6.0`, Root Switchable `v0.11.2`, and
   Internationalization `v0.1.8`.
3. Root Switchable `config.layout` must be a layout name, `nil`, `false`, or a
   callable invoked as `call(controller:)` — not a method Symbol.
4. `DevicesController` uses `recording_studio_layout` (core 6 `ControllerLayout`)
   instead of `RecordingStudio::UsesDefaultLayout`. The devices view calls
   `flat_pack_page_nav` instead of `recording_studio_page_nav`.
5. Keep `RecordingStudioMetrics::Api.register!(api: :operations)` in the host.
   This gem still registers definitions only.

## 0.5.2

### Host app steps

1. Bump to `0.5.2`. No schema or push-delivery changes.
2. Pin `recording_studio_metrics` at tag `v0.5.0` (`>= 0.3.0, < 0.6`) when
   other gems allow Metrics `0.5`. Keep `v0.3.1` if a sibling still requires
   `~> 0.2`.
3. Keep `RecordingStudioMetrics::Api.register!(api: :operations)` in the host.
   This gem still registers definitions only.

## 0.5.0

### Host app steps

1. Bump to `0.5.0`. No schema or push-delivery changes.
2. Pin `recording_studio_metrics` at tag `v0.3.1` (`>= 0.3.0, < 0.4`).
3. Keep `RecordingStudioMetrics::Api.register!(api: :operations)` in the host.
   This gem still registers definitions only.
4. Recording Studio MCP `0.17` lists `push_devices-by_platform`,
   `push_devices-active`, and `push_devices-new_over_time`. Only the last
   tool takes `from`, `to`, and `interval`.

## 0.4.0

### Host app steps

1. Bump to `0.4.0`. No schema or push-delivery changes.
2. Add `recording_studio_metrics` at tag `v0.2.0`. Hosts that expose the
   operations API should pin `recording_studio_api` `v0.6.11` and call
   `RecordingStudioMetrics::Api.register!(api: :operations)` once.
3. Authorize staff through Accessible `:view` on the AdminRoot recording.
   Push reads `site_admin_recording_resolver`, then `access_recording_resolver`.
   If that resolver raises, the metric is denied. This gem does not register
   Metrics API routes itself.

## 0.3.0

### Host app steps

1. Bump to `0.3.0`. No configuration or migration changes are required.
2. English screens stay the same. To offer another language, copy
   `recording_studio.notifications_push.*` from `config/locales/en.yml` into
   `config/locales/<locale>.yml` and list that locale in
   `config.i18n.available_locales`.
3. Do not add `RecordingStudio_Internationalization` to this gem. Add it in the
   host if you want a language selector.
4. Notification titles/bodies and stored device labels stay as written.
   `TestPush.new(title:, body:)` still wins over locale defaults.
5. Parent notifications `0.5.x` is compatible (`>= 0.3.0, < 1`). Dummy uses
   `v0.5.0`.

## 0.2.6

### Host app steps

1. Bump to `0.2.6`. ENV-only hosts need no changes.
2. Optional: store Firebase secrets in `bin/rails credentials:edit` under
   `firebase:` (`api_key`, `app_id`, `auth_domain`, `messaging_sender_id`,
   `project_id`, `storage_bucket`, `vapid_public_key`). `service_account_json`
   is required only to send and may be a nested hash or a JSON string.
3. Re-run `bin/rails generate recording_studio_notifications_push:install` if
   you want the initializer to show the credentials-then-ENV assignments.

## 0.2.2

### Host app steps

1. Bump to `0.2.2`. No configuration or migration changes are required.
2. Devices now render inside Recording Studio's default layout. If you overrode
   `recording_studio_notifications_push/blank`, include
   `RecordingStudio::UsesDefaultLayout` or set
   `layout "recording_studio/default_layout"` on that controller instead.
3. Remove any host copy of the devices PageNav. Core layout already draws
   back and close.
4. Confirm the host Tailwind entry scans FlatPack components and Recording
   Studio default layout views. Dummy writes those paths at `tailwindcss:build`
   with `rake tailwindcss:enhance_sources`.
5. The devices page no longer accepts a pasted Firebase installation id when
   Firebase is unset. Set `FIREBASE_*` and use Enable on this browser. Hosts
   that overrode the unconfigured branch should drop that field too.
6. Drop any host copy of Not getting alerts? and the help Modal on devices.

## 0.2.0

### Host app steps

1. Bump `recording_studio_notifications` to `0.3.0` (or later) first.
2. Bump `recording_studio_notifications_push` to `0.2.0`. No configuration or
   migration changes are required.

## 0.1.15

### Host app steps

1. Bump to `0.1.15`. No configuration or migration changes are required.

## 0.1.14

### Host app steps

1. Bump to `0.1.14` and hard-refresh the push devices page.

## 0.1.13

### Host app steps

1. Bump to `0.1.13` and hard-refresh the push devices page so the preloaded
   help modal JavaScript loads.
2. No configuration changes are required.

## 0.1.12

### Host app steps

1. Bump to `0.1.12` and refresh the devices page for the fact-checked browser
   and OS help.
2. On iPhone and iPad, make sure the PWA manifest has a clear app name. Users
   find that Home Screen web app name—not Safari or Chrome—in Settings →
   Notifications.

## 0.1.11

### Host app steps

1. Bump to `0.1.11` and refresh the devices page so the updated Mac Chrome
   help steps load.

## 0.1.10

### Host app steps

1. Bump to `0.1.10` and refresh the devices page so the help modal and client
   detection script load.

## 0.1.9

### Host app steps

1. Bump to `0.1.9` and refresh the devices page.
2. Enable and Manage notifications now share one row. After this browser is
   enabled, only Manage notifications stays visible.

## 0.1.8

### Host app steps

1. Bump to `0.1.8` and hard-refresh / re-register the service worker so it picks
   up absolute icon URL resolution.
2. Prefer absolute `https://…` icon URLs in `metadata[:icon]` when the host is
   not same-origin with the worker (path-only values still work and are
   absolutized in the worker).
3. **macOS Chrome:** the left OS badge is the Chrome app icon. Custom
   `icon` / `image` values show on Windows and Android; macOS may only show a
   small secondary thumbnail, or none.

## 0.1.7

### Host app steps

1. Bump to `0.1.7`.
2. To customize the OS banner thumbnail per notification, pass
   `metadata: { icon: "/your-icon.png" }` (or an https URL) into
   `RecordingStudioNotifications.notify`. The service worker still falls back
   to `/icon.png` when `icon` is omitted.

## 0.1.6

### Host app steps

1. Bump to `0.1.6` and refresh the devices page.
2. Removing a device uses Turbo `DELETE` and returns you to the devices list.
3. **Manage notifications** on the devices page opens the parent gem settings at
   `/notifications/settings` (or wherever that engine is mounted).

## 0.1.1

### Host app steps

1. Bump to `0.1.1` and restart so Propshaft digests pick up the refreshed
   service-worker extension.
2. Hard-refresh browsers (or unregister the old service worker) so they load the
   SW that calls `registration.showNotification` for native Chrome banners.
3. Native display is owned by the PWA service-worker extension
   (`showNotification`), not an in-page HTML toast.
4. Enable push on **each** browser under `/notifications/push/devices` — FCM
   only reaches registered installations for that account.
5. New route `POST /installations/:id/test_push` sends one FCM message for
   diagnostics. It is API-only and scoped to the current actor's own active
   installations. The devices page does not expose a send-test control.

## 0.1.0 (from gem template)

This repository was renamed from the Recording Studio gem template to
`recording_studio_notifications_push`. Template sample tables and capabilities
are gone.

### Host app steps

1. Add the gem and parent notifications gem.
2. Run `bin/rails generate recording_studio_notifications_push:install`.
3. Run `bin/rails generate recording_studio_notifications_push:migrations`.
4. Set Firebase ENV vars (see README). Service account JSON is required to
   **send**; UI registration can run without it.
5. Mount the engine (suggested `/notifications/push`).
6. Enable `:push` on notification types in the parent notifications initializer.
7. If using `recording_studio_pwa`, mount manifest + service-worker routes so
   the push SW extension can load.

### Breaking vs template

- Removes `recording_studio_notifications_push_pages` sample migration.
- Removes example capability hooks and template home controller.
- Version is `0.1.0` for the product gem (not a continuation of template `0.2.0`).

### Bundler note: notifications_email + Recording Studio 4.2

`recording_studio_notifications_email` `v0.3.4` gemspecs `recording_studio ~> 4.2`
and `recording_studio_notifications >= 0.3.0, < 1`. Root and dummy Gemfiles pin
that GitHub tag. Override with `RECORDING_STUDIO_NOTIFICATIONS_EMAIL_PATH` when
testing against a local checkout.

Root and dummy Gemfiles pin `recording_studio_pwa` to tag `v0.4.0` (service-worker
seam is on that tag). `recording_studio_notifications` is pinned to tag `v0.5.0`.
