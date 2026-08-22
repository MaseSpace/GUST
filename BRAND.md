# GUST — brand

## The name

One syllable, means moving air, and it's a verb-ish noun — a gust is something
that *happens*, suddenly and with force. That's the product: you hit a button,
air moves.

**Wordmark:** `GUST`, black weight, rounded, tracked wide (+2.4). Always
uppercase. Sub-label `fan control` in lowercase underneath at a fraction of the
size — the contrast between the shouty mark and the quiet descriptor is the joke.

**Tagline:** *Take the wheel.*

## The Beaufort idea

The organising principle. The Beaufort scale is the 200-year-old system for
describing wind by what it does to the world around you, and it maps onto fan
presets so naturally it feels found rather than invented:

| | Preset | Force | Behaviour |
|---|---|---|---|
| 🍃 | **Calm** | 0 | macOS decides. No override. |
| 💨 | **Breeze** | 3 | Silence first. Spins up late. |
| 🔥 | **Gale** | 8 | Runs cool and early. Costs some quiet. |
| 🌀 | **Hurricane** | 12 | Everything wide open. Loud on purpose. |

It gives four presets memorable names, an implied ordering anyone understands
without a legend, and a voice — the blurbs state the trade-off honestly rather
than selling. "Loud on purpose" is the whole tone in three words.

## Colour — the air scale

One continuous idea: cool air is cyan, hot air is red. Every temperature in the
app maps onto the same ramp, so the big readout, the thermal bar, the gauge arcs
and the curve marker are always telling the same story in the same language.

| | Hex | Use |
|---|---|---|
| Cool | `#38E1FF` | < 50°C, override-active accent |
| Breeze | `#3B82F6` | ~68°C, primary actions |
| Warm | `#FFB020` | ~82°C, warnings |
| Hot | `#FF4D4D` | > 95°C, guardian |
| Good | `#4ADE80` | safe / macOS-managed |

Surfaces are near-black with a blue cast (`#0B0F14` → `#131F1F`), so the air
scale is the only saturated colour on screen and always reads as data.

## The mark

A five-blade swept impeller. Not a petal-shaped pinwheel — the blades are narrow
at the hub, widen toward the tip, and rake backwards, which is what makes it read
as a *fan* rather than a flower. Seven blades in the app icon where there's room,
five and thinner in the menu bar where there isn't.

**It spins.** The menu bar icon rotates continuously at a speed derived from your
actual fan load — idle fans creep, pinned fans blur. Real RPM (~60 rev/sec) is far
too fast to read, so it's compressed onto a legible 0.4–5 rev/sec range. The icon
is a gauge you read without looking at a number.

It also changes state: monochrome template when macOS is in charge, cyan when
GUST is overriding, red when the Guardian has tripped.

## Voice

Plain, concrete, a bit dry. State trade-offs instead of hiding them.

- "macOS is managing your fans. GUST is only watching."
- "Slams the fans open if things get too hot, whatever you've set."
- "Everything wide open. Loud on purpose."

Never: "blazing fast", "supercharge", "optimize". The app takes something away
from macOS and hands it to you — the tone should be a steady hand, not a hype man.
