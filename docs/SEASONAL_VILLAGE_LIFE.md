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

Seasonal bookkeeping runs once per observed simulation day, without a full
terrain scan. Repaired bridges are reconciled each tick. Hosted FPS and long-run
economic balance still require live gameplay testing.
