# Jarz Courier

Android app for Jarz's own delivery couriers. Run sheet, proof of delivery, cash
accountability, the courier's own statement, and duty-scoped location tracking.

Backend: the `jarz_courier` Frappe app (which layers on `jarz_pos`). This app
speaks HTTP to it and knows nothing else about it.

Normative specs live in the `jarz_pos` repo: **`COURIER_CONTRACTS.md`** (frozen
contracts) and **`COURIER_APP_SPEC.md`** (scope, modules C1–C11).

---

## Product constraints

This is not a desk app. It is used one-handed, outdoors in direct sun, often
through a helmet visor, on cheap phones with patchy data. Everything below follows
from that:

- **Arabic-first with full RTL.** `ar` is the default locale regardless of the
  device setting — cheap handsets sold in Egypt ship set to English, and a courier
  who cannot read the UI cannot find the language switch. English is opt-in.
- **Light theme only.** An OLED-black UI is unreadable at noon.
- **64 dp minimum tap target, 76 dp primary actions**, versus Material's 48.
- **Every destructive action is confirmed** through a bottom sheet, which sits
  under the thumb rather than in the middle of the screen.
- **No dense tables.** Cards, big type, colour-coded status stripes.
- **Offline-first, non-negotiable.** Every write is durably queued before a socket
  is opened.

---

## Layout

```
lib/
├─ main.dart                       env → storage → Firebase, each independently survivable
└─ src/
   ├─ core/
   │  ├─ app.dart                  MaterialApp.router, locale, authenticated services
   │  ├─ router.dart               GoRouter with the consent → auth → duty gates
   │  ├─ constants/                api_endpoints, app_routes, storage_keys,
   │  │                            timing_config, tracking_config
   │  ├─ connectivity/             DNS-probe reachability (not "attached to a tower")
   │  ├─ device/                   DeviceIdentity → Courier Device fields
   │  ├─ diagnostics/              ErrorReporter — the single error seam
   │  ├─ env/                      ENV define → .env file resolution
   │  ├─ localization/             AppStrings (hand-written, ar + en), locale, formatters
   │  ├─ network/                  Dio, SessionInterceptor, cookies, Frappe envelopes
   │  ├─ offline/                  OfflineQueue, QueuedAction, ActionDispatcher, JsonCache
   │  ├─ session/                  SessionManager (sid only — never the PIN)
   │  ├─ sync/                     ActionTransport + OfflineSyncService (the retry policy)
   │  └─ ui/                       CourierTheme, BigActionButton, confirm sheet, status views
   └─ features/
      ├─ auth/       C1  phone + PIN, device binding
      ├─ consent/         PDPL location notice, versioned acceptance
      ├─ duty/       C2  start/end shift, float, vehicle; owns tracking start/stop
      ├─ run/        C3/C4  run sheet, stop detail, call/WhatsApp/navigate, transitions
      ├─ pod/        C5  camera + compression, signature, OTP, door-pin GPS
      ├─ cash/       C6  running totals, declare deposit
      ├─ account/    C7  read-only statement
      ├─ tracking/   C9/C10  foreground service, ping buffer, health self-diagnosis
      ├─ push/       C11 FCM
      └─ settings/       language, device id, diagnostics, sign-out
```

**Riverpod with manual providers only.** No `@riverpod`, no `riverpod_generator`,
no `build_runner`, no Freezed. Models are hand-written immutable classes with
tolerant `fromJson` (a missing key degrades, it never throws) — adding a field
server-side must not brick an installed app.

---

## The three things that matter most

### 1. The offline queue and its retry policy

`core/offline/offline_queue.dart` + `core/sync/offline_sync_service.dart`.

**Queue first, then send.** A write is durable before a socket is opened, so the
worst case is a delayed delivery, never a lost one.

The retry policy, stated plainly:

| Outcome | Action |
|---|---|
| Success | `markProcessed` |
| 4xx, or a vanished attachment | `markAsError` — retrying a rejection is pointless |
| 5xx, timeout, DNS, socket | `markAttemptFailed` — count, back off, park after 3 |

`markAttemptFailed` stamps `nextAttemptAt` **on the record**, so backoff survives a
process restart. Parked actions surface on the Tracking Health screen with retry
and discard, because an exhausted retry that nobody sees is data loss.

> The POS app's equivalent has `markAttemptFailed` but never calls it on the
> production path — transient failures hit a branch that logs and returns. The
> counter never moves, no backoff is applied, nothing escalates. That bug is
> deliberately not reproduced here, and `test/core/sync/offline_sync_service_test.dart`
> asserts it.

### 2. Idempotency

`request_id` is minted **once, when the courier taps**, and reused for every
replay. `Delivery Proof.request_id` and `Courier Deposit Declaration.request_id`
are `unique` server-side, and the three transitions take it as a kwarg
(COURIER_CONTRACTS.md §5 invariant 3).

The POD screen mints one id and passes it to **both** `upload_proof` and
`mark_delivered`, so a retried pair can never produce a delivery with two proofs
or a proof with no delivery.

### 3. Location, and the promise around it

- Tracking runs **only while a duty session is open.** `DutyNotifier` is the only
  code that starts or stops it, and `stop()` runs before the network write on
  shift end — unconditionally. The consent notice is a promise the architecture
  keeps, not a claim.
- **`ACCESS_BACKGROUND_LOCATION` is deliberately absent from the manifest and must
  stay absent.** The foreground service is started from the foreground, in direct
  response to the courier tapping "Start shift", which is what earns continued
  location access on the while-in-use grant alone. Declaring background location
  triggers a Play policy review of the whole app and, in the field, a majority
  denial rate.
- Pings are **motion-based** (`distanceFilter` ≈ 80 m), never on a timer. The
  repeat event only flushes the buffer and emits a stationary keep-alive.
- The **door pin** — a foreground GPS fix taken at the moment of delivery — is the
  most valuable thing this app produces. It is best-effort and never blocks a
  delivery.

---

## Environments

`--dart-define=ENV=staging|prod|local` selects `.env.staging` / `.env.prod` /
`.env.local`. A release build with **no** define resolves to **staging**, never
production.

```bash
flutter run  --dart-define=ENV=local
flutter build apk --flavor staging    --dart-define=ENV=staging
flutter build apk --flavor production --dart-define=ENV=prod
```

Firebase is optional at build time: `android/app/build.gradle.kts` applies the
google-services plugin only when a `google-services.json` is present, so the app
builds and runs (without push) before the Firebase project exists.

---

## Checks

```bash
flutter analyze   # must be clean — CI fails on infos too
flutter test
```

---

## Never reuse the POS app's release identity

Own `applicationId` (`com.jarz.courier`), own Firebase project, own App
Distribution tester list, own Shorebird app id. A courier build pushed to POS
staff, or the reverse, is a support incident.

`shorebird.yaml` ships with placeholder ids — run `shorebird init` against **this**
app id before the first release.
