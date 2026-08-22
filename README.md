<div align="center">

# GUST

**Take the wheel.**

A macOS menu bar app that gives you full override control of your Mac's fans —
instead of letting macOS decide for you.

</div>

---

## What it does

macOS runs your fans on a curve you can't see and can't change. It errs quiet,
which means it lets the chip cook and throttle before it lets the fans get loud.
GUST puts that decision back in your hands.

- **Live thermals** — CPU, hotspot, SSD, airflow and total system watts, straight from the SMC.
- **Four presets on the Beaufort scale** — Calm, Breeze, Gale, Hurricane.
- **A curve editor you can drag** — with a live marker showing exactly where your Mac is sitting on it.
- **Manual mode** — pin each fan to any RPM in its range, independently.
- **A menu bar icon that actually spins** — at a speed derived from your real fan load.

## Safety

Forcing fans is easy. Forcing them *safely* is the whole job. Three things are
built in, and all three live in the privileged daemon rather than the UI,
because the UI is the part that can crash:

| | |
|---|---|
| **Guardian** | If temperature crosses your limit, the fans go wide open regardless of what you've set. Latches until it cools 5°C below the limit, so it can't oscillate. |
| **Watchdog** | The app checks in every 1.5s. If the daemon stops hearing from it for 20s — app quit, crash, hang, logout — the fans go back to macOS control automatically. |
| **Clean exit** | Quitting GUST, or stopping the daemon, hands the fans back immediately. Fans are never left pinned. |

You also can't set a fan outside its own firmware `min`…`max`; those bounds are
read from the SMC per fan, not assumed.

## Install

```bash
./build.sh
```

Then drag `build/Gust.app` to `/Applications`, open it, and click **Install engine**.

Changing fan speed requires writing to the SMC, which requires root. GUST ships
a small daemon (`gustd`) for exactly that and nothing else. Installing it asks
for your admin password once. **Settings → Remove engine…** reverses it completely.

## How it's put together

```
Gust.app ──socket──> gustd (root)
   │                    │
   │ reads SMC          │ writes SMC
   └─ unprivileged ─────┘
```

Reading sensors needs no privileges, so the app polls them itself — the readout
keeps working even before the engine is installed. Only writes cross the
privilege boundary, over a UNIX socket at `/var/run/gust.sock` that's `root:admin
0660`, speaking newline-delimited JSON.

The daemon owns the control loop. The app sends a *policy* — mode, curve,
guardian limit — not individual fan commands. That's what makes the watchdog
meaningful: the daemon keeps running the curve on its own, and the absence of
check-ins is what tells it to stand down.

| Path | |
|---|---|
| `Sources/CSMC` | SMC access. In C, because the IOKit struct padding is unforgiving. |
| `Sources/GustKit` | Sensor discovery, fan model, curve maths, IPC. |
| `Sources/gustd` | The privileged engine: control loop, watchdog, guardian. |
| `Sources/GustApp` | Menu bar app and UI. |
| `Sources/GustGlyph` | The fan mark, shared by the menu bar icon and the app icon. |

### Hardware support

Nothing is hardcoded to one Mac. On launch GUST enumerates every SMC key the
machine exposes and works out which ones are real:

- **Fans** from `FNum`, with per-fan `F<n>Mn`/`F<n>Mx` bounds and `F<n>Ac`/`F<n>Tg`/`F<n>Md`.
- **Apple Silicon temps** from the `Tp`/`Tc`/`Te` cluster sensors — `…a` variants
  average, `…z` variants hotspot, with `TCMz` preferred as the SMC's own CPU rollup.
- **Intel temps** from `TC0P`/`TC0D`/`TC0E`, as a fallback.
- Sensors reading implausible values are discarded rather than displayed.

Writes preserve each key's native type: Apple Silicon fan keys are `flt`, Intel's
are `fpe2`. Writing the wrong encoding writes garbage to your SMC.

### Development

```bash
swift run gusticon Resources && iconutil -c icns Resources/Gust.iconset -o Resources/Gust.icns
```

The app also takes `--snapshot <path>` to render the popover straight to a PNG,
plus `--mode curve|manual` and `--hide-banner`, for iterating on the design
without launching a menu bar item.

Daemon logs: `/var/log/gustd.log`.

## Caveats

- **Unsigned.** There's no Developer ID on this machine, so the app is ad-hoc
  signed and `SMJobBless` isn't available — hence the LaunchDaemon install. macOS
  may need a right-click → Open the first time.
- **Launch at login** uses `SMAppService`, which can be unreliable for unsigned apps.
- Tested on an M1 iMac (iMac21,1, two fans) on macOS 26.5. Intel paths are written
  from the documented key layout but unverified here.
