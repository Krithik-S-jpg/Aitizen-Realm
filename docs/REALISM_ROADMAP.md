# Realism roadmap

## Current pass

- Adult male/female directional atlases: standing turn, rear walking, front/rear crate carrying. Distance-driven walking and foot-aligned frames. Existing work/rest art remains in use.
- Settlement paths select one reachable gathering court and prefer existing paths. Full footprints and terrain transitions remain obstacles; existing homes are not relocated.
- Wildlife respects complete building footprints and keeps named herds separate. Existing feeding, drinking, danger and comfort routines remain authoritative.

These changes are a bounded polish pass, not a complete animation or settlement-generation overhaul. Crate carrying currently follows the existing wood-in-inventory trigger; task-specific load selection is still needed.

## Next stages, in order

1. **Movement and loads:** explicit carried-item state, empty-handed return trips, pickup/set-down frames, turn poses while carrying, matching eight-direction animations. Check feet at every frame and walking speed against ground distance.
2. **Settlement planning:** reserve a square before placing buildings, orient actual doors toward shared routes, allocate gardens and workshop storage within non-overlapping parcels. Preview changes to old settlements instead of moving occupied buildings automatically.
3. **Wildlife life:** dedicated drinking/grazing/rest transitions, species-specific spacing and family groups, stable shore targets and alarm propagation. Test threatened animals interrupting every leisure action.
4. **Terrain composition:** fewer isolated ledges, connected ridges, consistent cliff materials, erosion around river bends, water depth and flow matching terrain. Preserve routes and saved structure foundations.
5. **Light and atmosphere:** one sun direction for asset shadows, soft contact shadows, occupancy-driven window lights, weather-dependent wind and restrained mist. No full-screen effect that hides gameplay.
6. **Human detail:** clothing wear, tools visibly held during work, seated meals and short social gestures, task-specific sound at nearby visible activities.

## Performance and acceptance

Use the same populated browser fixture before/after each stage: 32 citizens, 16 homes, rain and camera movement. Record median and p95 frame time, draw calls, asset size and network payload. Test on the deployed build too; local fixture numbers are not hosted FPS.

Keep static geometry cached, atlas textures shared, effects culled off-screen and reduced by quality settings. Add no per-frame image scans. Do not promise 60 FPS without measurement. Validate old saves and disconnected/reconnected sessions before publication.

## Validation for this pass (2026-11-29)

- 19 backend settlement/wildlife tests passed.
- Godot directional frame/bounds/scale/turn tests and action-clock regression passed.
- Both adults inspected in the engine animation preview.
- Local browser Performance fixture: 30.0003 FPS, median 33.3 ms, p95 33.8 ms, worst 41.0 ms, 61 draw calls; no console errors. This fixture tests rendering, not backend herd decisions or automatic settlement placement.
- Web export completed; PCK 100,836,256 bytes. Hosted performance and deployment are not verified by this local result.
