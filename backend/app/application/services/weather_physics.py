"""Bounded environmental interactions; no client-owned physics state."""
from app.domain.models.resource import ResourceType


def advance(world, tick):
    state = world.ecology.setdefault("weather_physics", {"tick": -1})
    if tick <= state["tick"] or tick % 12:
        return
    state["tick"] = tick
    warnings = []
    banks = world.hydrology.get("banks", [])
    for bank in banks:
        tile = world.retrieve_tile(bank["x"],bank["y"])
        if tile and tile.metadata.get("flood_warning") == "rising_water":
            warnings.append(("rising_water","River rising","Low ground may flood. Keep crossings clear.",tile))
            break
    if world.hydrology.get("flooded_tiles",0):
        warnings.append(("flood","Flood warning","Move citizens and supplies away from flooded banks.",None))
    snowy = next((t for c in world.chunks.values() for t in c.tiles.values() if t.metadata.get("snow_cover",0) > .6),None)
    if snowy:
        warnings.append(("snow","Deep snow","Travel is slower. Citizens need shelter and warmth.",snowy))
    active = {key for key,_,_,_ in warnings}
    episodes = state.setdefault("episodes", {})
    for key in list(episodes):
        if key not in active:
            del episodes[key]
    state["alerts"] = []
    for key,title,summary,tile in warnings:
        started = episodes.setdefault(key,tick)
        state["alerts"].append({"id":f"weather:{key}:{started}","tick":started,"title":title,
                                "summary":summary,"event_type":"weather","severity":"danger" if key == "flood" else "warning",
                                "x":tile.x if tile else None,"y":tile.y if tile else None})
    occupied = {p for s in world.structures.values() for p in s.footprint}
    occupied |= {(r.x, r.y) for r in world.resources.values() if not r.depleted}
    for resource in world.resources.values():
        if resource.resource_type != ResourceType.LOG or resource.depleted or resource.is_reserved(tick):
            continue
        tile = world.retrieve_tile(resource.x, resource.y)
        if tile is None or not (tile.metadata.get("flooded") or tile.terrain.value == "WATER"):
            continue
        target = tile.metadata.get("flow_to")
        if target is None:
            candidates = [t for t in world.get_neighbors(tile.x,tile.y) if
                          (t.metadata.get("flooded") or t.terrain.value == "WATER") and
                          float(t.metadata.get("elevation",0)) < float(tile.metadata.get("elevation",0))]
            if not candidates:
                continue
            target_tile = min(candidates,key=lambda t:(t.metadata.get("elevation",0),t.x,t.y))
            target = [target_tile.x,target_tile.y]
        destination = world.retrieve_tile(*target)
        if destination is None or tuple(target) in occupied or abs(target[0]-tile.x)+abs(target[1]-tile.y) != 1:
            continue
        if not (destination.metadata.get("flooded") or destination.terrain.value == "WATER"):
            continue
        if float(destination.metadata.get("elevation",0)) > float(tile.metadata.get("elevation",0)):
            continue
        occupied.discard((resource.x,resource.y))
        resource.x,resource.y = target
        occupied.add(tuple(target))
        resource.state_changed_tick = tick
    # Damage grows slowly; never remove a resident's home automatically.
    from app.domain.models.calendar import get_calendar_control
    fraction = min(1,12/get_calendar_control().ticks_per_day)
    for structure in world.structures.values():
        if not structure.completed:
            continue
        tiles = [world.retrieve_tile(*p) for p in structure.footprint]
        depth = max((float(t.metadata.get("flood_depth",0)) for t in tiles if t),default=0)
        snow = max((float(t.metadata.get("snow_cover",0)) for t in tiles if t),default=0)
        exposure = depth*3 + max(0,snow-.8)*2
        structure.condition = max(0,structure.condition-exposure*fraction)
        if depth > .1 and structure.structure_type.value in {"CAMPFIRE","TORCH"}:
            structure.fuel = 0
