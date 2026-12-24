# Integration with RecordingStudioNotifications

This gem is a **channel addon**. It does not own notification rows, preferences,
or delivery jobs.

## Responsibilities

| Layer | Owner |
|---|---|
| Notification + delivery records | `recording_studio_notifications` |
| Channel preference + cadence | `recording_studio_notifications` |
| `:push` adapter + FCM HTTP v1 | this gem |
| Device installation rows | this gem (`recording_studio_notifications_push_installations`) |
| Email delivery | `recording_studio_notifications_email` |
| Service worker shell | `recording_studio_pwa` (extension seam) |

## Registration

On `to_prepare`, the engine calls:

```ruby
RecordingStudioNotificationsPush.register!
# => RecordingStudioNotifications.register_channel(:push, adapter)
```

The adapter implements `#deliver(notification:, delivery:)` and
`#deliver_rollup(notifications:, deliveries:, rollup_key:, cadence:,
period_starts_at:, period_ends_at:, idempotency_key: nil)`.

`#deliver_rollup` raises `ArgumentError` when the group is empty, the
delivery list does not match, or the items span more than one recipient or
notification type. A group of one calls `#deliver` with that notification's
own title, body, url, and data. A group of two or more sends one summary
push to the recipient's active installations. The summary copy is
`payloads.rollup_title` and `payloads.rollup_body`. The click URL is the
mounted Notifications inbox. When no host is configured, `data.url` stays
the relative inbox path and `fcmOptions.link` is omitted.

## Delivery flow

1. Host calls `RecordingStudioNotifications.notify(...)` for a registered
   type, passes that type's declared `params`, and selects `:push`. The
   registration supplies `title_key` and `body_key`. `notify` rejects those
   keys.
2. Parent creates a delivery row and invokes the registered adapter.
3. `FcmAdapter#deliver` renders inside
   `RecordingStudioNotifications.with_recipient_locale(notification.recipient)`,
   then loads active `Installation` rows for that recipient. Title and body
   come from `delivery_payload_for`. A blank title uses the fallback key
   `recording_studio.notifications_push.payloads.fallback_title`.
4. Each installation is targeted FID-first (`firebase_installation_id`, then
   `legacy_fcm_token`).
5. `FcmClient` exchanges `FIREBASE_SERVICE_ACCOUNT_JSON` for a Google OAuth
   token and POSTs to FCM HTTP v1.
6. `UNREGISTERED` / `NOT_FOUND` / invalid registration token responses disable
   that installation.
7. Delivery succeeds when **at least one** installation send succeeds.
8. If no installations exist, or every send fails, the adapter raises
   `DeliveryError`.
9. Grouped delivery uses the same installation loop, token cleanup, and
   success rule. Notifications retries a failed rollup with no attempt
   limit. After every installation is disabled, later retries raise
   `DeliveryError` because no active installation remains.

Web payloads are **data-only** (title, body, and url in `data`). The PWA
service-worker extension always calls `registration.showNotification` for
the native Chrome OS banner — not an in-page HTML alert.

## Diagnosing a missing notification

An FCM `200` only means FCM accepted the message. The devices page does not
send a test push or show a local banner. Use `POST /installations/:id/test_push`
on an installation you own. `RecordingStudioNotificationsPush::TestPush`
returns `accepted`, `status`, and `error` so you can tell FCM refusal from a
browser that never displayed the message.

## PWA seam

When `RecordingStudioPwa` is loaded, this engine registers:

```ruby
RecordingStudioPwa.register_service_worker_extension(
  "recording_studio_notifications_push/service_worker_push"
)
```

The partial adds `push` and `notificationclick` handlers that call
`showNotification` from the payload (with `/icon.png` by default). When the
payload has no title, the worker uses `payloads.fallback_title` as a JSON
string literal.

Pass a custom thumbnail with notification metadata:

```ruby
RecordingStudioNotifications.notify(
  ...,
  metadata: { icon: "/push-icon-coral.png" }
)
```

The FCM adapter copies `metadata[:icon]` into the data-only payload as `icon`.
## Mount points

Suggested host routes:

```ruby
mount RecordingStudioNotifications::Engine, at: "/notifications"
mount RecordingStudioNotificationsPush::Engine, at: "/notifications/push"
```

Devices UI: `/notifications/push/devices` (Recording Studio default layout)  
Installations JSON: `POST/DELETE /notifications/push/installations`

Customer-facing devices copy, flashes, Stimulus strings, and default payloads
this gem generates use Rails I18n under
`recording_studio.notifications_push.*`. The engine ships English only.
Notification rows store the type's title and body keys. Push renders those
keys in the recipient's locale. See the README Internationalization section.
