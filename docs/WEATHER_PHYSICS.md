# Weather and environmental physics

The backend owns snow, moisture, flood occupancy, damage and drifting logs. All are checkpointed in existing world/structure/resource fields. Godot renders precipitation and surface masks; it does not decide whether a citizen can cross a flooded bank.

## Implemented

- Wind-driven snow with layered sizes, lateral drift and edge fade; restrained rain strokes, water/ground splashes and roof drips. Interior cave/underwater views suppress precipitation. Ground splashes skip roof footprints.
- Chunk-budgeted cold accumulation, warm melting, wetness, depth and cold/deep-snow metadata. Live scene snapshots send compact surface-condition rows. Shared offline masks add snow to upper exposed tree/building surfaces; terrain becomes snowy or wet with occasional puddles.
- Four-step connected floodplain expansion, increasing thresholds across rising ground, ridge barriers, recession and saved underlying walkability. Soil saturation and recent melt increase flood pressure. Completed bridges remain passable.
- Rising-water/flood/deep-snow notifications, deduplicated by hazard episode. Existing evacuation, warmth-seeking and repairs remain in use.
- Deep snow slows navigation, costs energy and is compacted by footsteps. Wet exposure increases cold pressure.
- Unreserved loose logs drift one tile per 12 ticks along downhill water flow; occupied destinations are avoided. Flood/snow exposure gradually wears structures; flooded fires extinguish. Existing repair jobs restore condition using materials.

## Limits and next stage

This is a bounded tile simulation, not continuous fluid dynamics or rigid-body physics for every object. Flood spread is limited to four land steps from water for cost control. Snow masks approximate exposed surfaces; roof-load deformation and branch breakage are not simulated. Water does not yet freeze into walkable ice.

Dedicated drainage/levee construction, raised-foundation upgrades, shovel jobs, supply evacuation and coordinated rescue still need design, controls and tests. Avalanches remain a later feature. Do not describe those as implemented. Existing solid footprints, slope navigation and tree-fall visuals are retained.

## Validation

Run weather physics, hydrology, regional environment, editor, navigation, needs and flood-response tests. Godot `TestWeatherWorld.gd` checks propagation and thaw reset and renders the snow preview. Browser fixture accepts `weather=SNOW` alongside its existing quality/environment parameters. Record a fresh browser measurement before publishing; native preview performance is not a hosted FPS result.

Validated December 2, 2026: 38 backend tests passed. Godot weather and flood fixtures passed during this change. Local browser Performance preset, 32 citizens, 16 homes and camera movement, 300 sampled frames:

| Weather | FPS | Median frame | P95 frame | Draw calls |
| --- | ---: | ---: | ---: | ---: |
| Snow | 29.79 | 33.4 ms | 38.6 ms | 350 |
| Rain | 30.00 | 33.3 ms | 34.8 ms | 76 |

Snow terrain tint is now baked into the cached terrain mesh instead of issuing individual overlay polygons. This reduced the snow fixture from 2,808 draw calls and about 17 FPS. These synthetic local results do not measure hosted network latency or backend population load; hosted FPS remains unverified.
