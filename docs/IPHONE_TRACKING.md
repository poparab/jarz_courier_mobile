# iPhone couriers — how tracking works, and how to make it as complete as it can be

There is no native iOS courier app, on purpose: it would cost $99/year forever, need
a Mac, and TestFlight builds expire every 90 days. An iPhone courier instead uses
**two free things together**:

| Job | Tool | Why |
|---|---|---|
| The work — run sheet, arrived / delivered / failed, POD photo, cash | **The courier web app** in Safari, `https://<site>/courier/` | Same code as the Android app, built for the browser |
| Background location | **OwnTracks** (free, App Store) | Safari cannot send location in the background *at all* |

Everything below is about getting the second half to report as much as an iPhone
will ever allow. None of it costs money.

## 1. One-tap setup (do this, not hand configuration)

In the courier web app: **Settings → Tracking health → iPhone location tracking**.

1. **Install OwnTracks** — opens the App Store.
2. **Import my settings into OwnTracks** — opens an `owntracks:///config?inline=…`
   link. OwnTracks imports the whole configuration: our endpoint, the courier's own
   API credentials, continuous ("Move") mode, and the three remote-command switches
   the server relies on (`cmd`, `remoteConfiguration`, `allowRemoteLocation`).

Hand configuration is the failure mode this replaces. A device that misses one of
those switches **silently ignores every command the server sends**, and nothing on
our side can tell.

The credentials are the courier's *own* API key pair, minted for their account on
first use and reused after that. They grant exactly what the courier's password
grants, to the courier — no shared secret exists.

## 2. What the server does to the device, automatically

OwnTracks executes commands it finds in our HTTP response. On every ping the server
decides, per courier:

| Situation | Command sent | Effect on the phone |
|---|---|---|
| Courier **has orders out** and the device is not in Move mode | `setConfiguration { monitoring: 2, locatorInterval: 30, locatorDisplacement: 25 }` | Continuous reporting: a fix every 30 s or 25 m |
| Courier has **no orders out** | `setConfiguration { monitoring: 1 }` | Apple's significant-change service (~500 m / ~5 min). Saves battery, and stops tracking the courier's evening |
| The run sheet changed | `setWaypoints` with each **pinned** stop as a 100 m geofence | iOS wakes OwnTracks on entering/leaving the geofence even when it will not for a periodic fix, and the app reports the crossing *with its position* — the most reliable "arrived at the door" signal iOS offers |
| A message arrived with no position while orders are out | `reportLocation` | The phone sends a fix now |

"Orders out", not "on duty", is the switch: a duty auto-opens on the first ping of
the day, so "on duty" is true whenever the phone is on. Orders out is the honest
signal for when dense tracking is worth the battery.

Geofence crossings are ingested as **positions**, not as "Arrived". A geofence fires
when the courier drives past the block too, and an `arrived_at` nobody can later
distinguish from a real one is worse than none.

## 3. What only the courier can do — the checklist

These are iOS settings. The server cannot set them, and each one silently caps what
the phone will report. The setup screen lists them; here is why each matters.

| Setting | Where | Why it matters |
|---|---|---|
| Location → **Always** | Settings → OwnTracks → Location | "While Using" means nothing arrives once the screen locks |
| **Precise Location ON** | same screen | Off, iOS hands OwnTracks a ~3 km circle. Every fix is useless and the anomaly detectors see a courier teleporting |
| **Background App Refresh ON** | Settings → General → Background App Refresh | Off, iOS stops waking the app |
| **Low Power Mode OFF** during the shift | Settings → Battery | Low Power Mode throttles background location aggressively; Move mode degrades to a trickle |
| **Add the web app to the Home Screen** | Safari → Share → Add to Home Screen | Not for location. It unlocks web push and protects the offline queue from Safari's storage eviction |

Two facts to set expectations honestly:

* **If the courier force-quits OwnTracks, periodic reports stop.** iOS relaunches it
  for significant-change and geofence events, which is one reason the server pushes
  geofences — but the 30 s stream is gone until the app is opened again.
* **Nothing can override a courier who revokes the permission.** The stale-ping
  watchdog is the control here: no position for 20 minutes on an open run raises an
  anomaly and a push to the branch. The answer to silence is a phone call.

## 4. "Is it working?"

The same screen shows what the **server** last heard: how many seconds ago, in which
mode, how many orders are out and how many of them have a map pin. That is the only
proof the courier has — OwnTracks has no UI of ours. A courier who has just imported
the settings should see "Last position received … s ago" within a minute of walking
around outside.

## 5. What is deliberately weaker than Android

* **No mock-GPS detection.** iOS exposes no mock-provider signal at any layer, so a
  fake-GPS app on the iPhone is undetectable. Door pins captured through the web app
  are therefore ranked `courier_web` (35), below a verified Android capture (40), so
  a real capture can always overwrite them.
* **Geofences need pins.** A stop with no address coordinates cannot be a geofence.
  Until addresses are pinned, the geofence lever does nothing — see the address-pin
  problem in the project notes; it is the biggest gap in the whole system.
