# Animation and world polish — 2026-11-29

Implemented in this pass:
- Per-citizen action clocks preserve work-cycle continuity across server snapshots, reset on action changes, and clean up on removal.
- Work body motion and contact flecks use the same 1.2-second cycle.
- Subtle idle/rest breathing stays anchored to the sprite's foot pivot.
- Waterfalls use depth gradients and fading flow streaks, with landing foam at Balanced/High detail; Performance retains the simpler landing line.
- Connected cliff faces include sparse mineral seams; geometry and navigation remain unchanged.

Validation: action-clock regression, adult atlas/pivot/carry/frame-timing tests, terrain depth regression, web export, and elevated-world visual preview.

Scope: existing artwork is reused. This does not add new directional turning frames, new carrying/work sprites, settlement layout changes, wildlife animations, or a new terrain-generation system. Those broader parts of the requested polish remain outstanding.

Browser validation: the visible final run averaged 30.015 FPS, median 33.3 ms, p95 33.9 ms, worst 46.1 ms; no console errors. Earlier runs measured 16.99 and 26.18 FPS, and a run with repeated one-second pauses measured 9.49 FPS. Results depend on foreground visibility and system load; the final value is a local synthetic test, not hosted gameplay. Previous-build comparison measured 29.82 FPS.
