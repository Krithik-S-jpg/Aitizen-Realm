# Seasonal village life

The existing simulation calendar drives this update, not the player's wall clock.
New fields have defaults so older world saves load without a migration.

- Spring: adults tend known farm seed beds; existing regional rain, snowmelt,
  river levels and animal breeding remain authoritative.
- Summer: ripe crops are harvested, safe gatherers can use known finite fisheries,
  and residents bring surplus to storage as a local market supply point.
- Autumn: residents preserve fish at learned drying racks, stock real reserves,
  gather wood, fuel fires and repair worn structures.
- Winter: fires consume actual delivered wood, cold evenings use existing indoor
  shelter routines, and deeply snowbound built roads block navigation until thaw.

Seasonal tasks navigate to entrances, take three work ticks, respect capacity,
and yield to survival, threats, storms and existing commitments. Jobs and history
survive save/load. There are no free resources or teleporting workers.

Daily drought/flood exposure increases crop stress and reduces eventual yields;
standing food can be lost. Three days of low reserves creates a shortage event,
and restored reserves create a recovery event. Storms wear bridges; below 40%
condition they close to navigation, reopening only after repairs reach 70%.
Existing ungrouped adults may join a nearby settlement after three days when
its reserves are adequate. No new citizens are spawned by this feature.

Nearby witnesses remember events; model prompts receive personal memories and
seasonal priorities. The player dashboard shows the current seasonal priority;
the existing game notification feed receives major events. History is bounded
to 120 world events and 200 personal memories.

In summer, adults with six wood and four fiber can upgrade a known storage
building into a covered market stall. The upgrade retains its inventory and
footprint and persists in saves. Food bins reflect actual stock; an empty stall
does not invent produce. Timber counters, striped awnings, light wind movement,
snow caps and evening lanterns are drawn in the visible-object pass.

Seasonal work pairs existing body poses with animated hoes, hammers, parcels,
fish and fuel logs. These are tool and material animations, not newly illustrated
full-body frame sets. Reduced detail disables extra particles and awning motion.
Closed bridges display a crossed timber barrier.

Market visitors collect one diet-compatible food from real stall reserves;
there is no currency or free stock. A single attendant can work at each stall
at a time, with one attendance per citizen per day. Market work and outdoor
meals reserve distinct walkable nearby spots, persisted with appointments.
Navigation still validates the route and cancels unreachable appointments.

Deciduous foliage uses calendar-driven tint progression; high-detail autumn
trees draw at most two falling leaves per visible tree. Existing snow masks
follow actual surface snow. Farms show growth, stress droop and bare-field
stubble. Severe storms wear roofs, visible damage disappears with repairs,
and the tile inspector explains condition, crop stress and empty reserves.
These effects share the existing culled rendering pass; no extra nodes or
unbounded particle emitters are created. Full leafless winter tree artwork
and economic buying/selling remain outside this implementation.

Seasonal bookkeeping runs once per observed simulation day, without a full
terrain scan. Repaired bridges are reconciled each tick. Hosted FPS and long-run
economic balance still require live gameplay testing.

Local compatibility-renderer stress test (1152x648, 64x64 terrain, 520 resources,
48 characters, 24 farms/stalls, autumn/rain): optimized high-detail run averaged
31.2 FPS, p95 43.67 ms. A later performance-mode run averaged 19.7 FPS, p95
65.40 ms, 1185 draw calls versus 1416 at high detail. This variability is a
failed reliable-30-FPS gate, not evidence of smooth hosted performance.
Ambient tree redraws are capped at 48 visible trees (zero in performance mode),
static resource redraws are skipped, and unchanged draw ranks are retained.
The benchmark keeps its existing 55 FPS desktop gate; --performance uses the
requested 30 FPS target. Hosted-browser profiling remains outstanding.
After replacing the fixed mature-farm overlay, the final performance-mode run
averaged 46.5 FPS, median 19.76 ms, p95 31.07 ms, worst 44.48 ms. It passed the
local average-FPS gate, but earlier variability and occasional long frames
mean this is not a guarantee of a locked hosted-browser frame rate.
