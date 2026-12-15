"""Sparse, deterministic disturbances. No terrain-wide per-frame updates."""
from uuid import uuid5, NAMESPACE_URL
from app.domain.models.calendar import get_calendar_control
from app.domain.models.entity import EntityKind
from app.domain.models.resource import ResourceNode, ResourceType
from .seasonal_life import record

MESSAGES = {
    "wildfire": "Wildfire in dry woodland. Leave the burn zone.",
    "eruption": "A vent erupted. Stay clear of hot rock.",
    "quake": "Earthquake. Move clear of damaged structures.",
    "landslide": "A slope collapsed. Avoid the debris.",
    "channel": "Floods cut a new channel through the bank.",
    "ore_exposed": "A rockfall exposed a mineral deposit.",
    "ruin": "An unused building is returning to woodland.",
    "drought": "Low water exposed a strip of lakebed.",
    "storm": "A local storm is approaching. Seek cover.",
}


def mark(state, kind, x, y, until):
    marks = state.setdefault("marks", {})
    marks[f"{kind}:{x},{y}"] = [x, y, kind, until]
    if len(marks) > 96:
        del marks[min(marks, key=lambda k: marks[k][3])]


def disturb(world, tick, kind, tile, generation=0):
    state = world.ecology.setdefault("planet", {})
    active = state.setdefault("active", {})
    x, y = tile.x, tile.y
    key = f"{x},{y}"
    if key in active or len(active) >= 12:
        return
    duration = 96 if kind == "wildfire" else 48
    active[key] = [x, y, kind, tick+duration, generation]
    for site in world.structures.values():
        if (site.x-x)**2+(site.y-y)**2 <= (9 if kind == "quake" else 1):
            site.condition = max(0, site.condition-12)
    for node in world.resources.values():
        if (node.x,node.y) != (x,y) or node.is_reserved(tick):
            continue
        if node.resource_type == ResourceType.TREE and kind in {"wildfire","eruption"}:
            fell(node, tick)
    if kind in {"landslide", "eruption", "quake"}:
        expose(world, tile, tick)
    if not generation:
        record(world, tick, kind, MESSAGES[kind], x, y)


def fell(tree, tick):
    tree.quantity = tree.produce_quantity = tree.growth = 0
    tree.visual_state = "fallen"
    tree.state_changed_tick = tick
    tree.growth_per_tick = max(tree.growth_per_tick, .0002)
    tree.regeneration_per_tick = max(tree.regeneration_per_tick, .002)


def expose(world, tile, tick):
    # Finite, adjacent deposits. Never refill a mined vein on a repeat quake.
    occupied = {(r.x,r.y) for r in world.resources.values()}
    occupied.update(p for s in world.structures.values() for p in s.footprint)
    for t in world.get_neighbors(tile.x, tile.y):
        if not t.walkable or (t.x,t.y) in occupied or t.metadata.get("vein_exposed"):
            continue
        if any(e.active and (e.x,e.y)==(t.x,t.y) for e in world.entities.values()):
            continue
        key = uuid5(NAMESPACE_URL, f"vein:{world.seed}:{t.x}:{t.y}")
        world.resources[str(key)] = ResourceNode(id=key, resource_type=ResourceType.ORE,
            x=t.x,y=t.y,quantity=6,capacity=6)
        t.metadata["vein_exposed"] = True
        record(world,tick,"ore_exposed",MESSAGES["ore_exposed"],t.x,t.y)
        break


def hazards(world):
    return world.ecology.get("planet", {}).get("active", {}).values()


def nearby(world, actor):
    if actor.metadata.get("in_cave") or actor.metadata.get("underwater"):
        return []
    return [(row[0],row[1]) for row in hazards(world) if actor.distance_squared_to(row[0],row[1])<=16]


def scene(world):
    state = world.ecology.get("planet", {})
    return [row[:3] for row in hazards(world)] + [row[:3] for row in state.get("marks", {}).values()]


def advance(world, tick, cal):
    if tick % 12:
        return
    state = world.ecology.setdefault("planet", {})
    if tick <= state.get("tick",-1):
        return
    state["tick"] = tick
    day = get_calendar_control().ticks_per_day
    marks = state.setdefault("marks", {})
    for key, row in list(marks.items()):
        if row[3] <= tick:
            del marks[key]
    active = state.setdefault("active", {})
    for key, (x,y,kind,end,depth) in list(active.items()):
        tile = world.retrieve_tile(x,y)
        if not tile:
            del active[key]
            continue
        wet = tile.metadata.get("flooded") or tile.metadata.get("surface_wetness",0) > .45
        if tick >= end or (kind == "wildfire" and wet):
            del active[key]
            scar = "ash" if kind in {"wildfire","eruption"} else "rubble"
            tile.metadata["scar_until"] = tick + day*20
            mark(state,scar,x,y,tick+day*20)
        elif kind == "wildfire" and depth < 4 and tick == end-72:
            for t in world.get_neighbors(x,y):
                if t.terrain.value not in {"GRASS","MEADOW","FOREST","SAVANNA"}:
                    continue
                if t.metadata.get("soil_moisture",.5)<.22 and not t.metadata.get("flooded") and t.metadata.get("scar_until",0)<=tick and f"{t.x},{t.y}" not in active:
                    disturb(world,tick,kind,t,depth+1)
                    break
    for actor in world.entities.values():
        if not actor.active or actor.kind != EntityKind.ANIMAL or actor.metadata.get("marine") or actor.metadata.get("cave_animal") or actor.metadata.get("altitude",0)>0:
            continue
        tile = world.retrieve_tile(actor.x,actor.y)
        if tile and (tile.metadata.get("snow_cover",0)>.15 or tile.metadata.get("surface_wetness",0)>.55):
            mark(state,"tracks",actor.x,actor.y,tick+48)
    if tick%48==0:
        for patch in world.weather_patches:
            if patch["expires"]<=tick or patch["weather"]!="RAIN" or patch["intensity"]<.9:
                continue
            x,y=patch["x"],patch["y"]
            mark(state,"lightning",x,y,tick+12)
            for actor in world.entities.values():
                if actor.active and actor.kind==EntityKind.AGENT and actor.needs and actor.distance_squared_to(x,y)<=9 and not actor.metadata.get("in_cave"):
                    actor.needs.safety=max(0,actor.needs.safety-3)
            break
    if state.get("day") == cal.day:
        return
    state["day"] = cal.day
    daily(world, state, tick, cal, day)


def divert(world, bank, tick):
    """Find a flooded bypass that rejoins the same river farther downstream."""
    state = world.ecology.setdefault("planet", {})
    routes = state.setdefault("routes", [])
    if len(routes)>=8:
        return
    start = (bank.x,bank.y)
    blocked = {tuple(p) for route in routes for p in route["path"]}
    blocked.update(p for s in world.structures.values() for p in s.footprint)
    blocked.update((a.x,a.y) for a in world.entities.values() if a.active)
    if start in blocked:
        return
    for source in world.get_neighbors(*start):
        origin = (source.x,source.y)
        if origin in blocked or not source.metadata.get("river"):
            continue
        downstream = set()
        current = source
        for _ in range(10):
            dest = current.metadata.get("flow_to")
            if not dest or tuple(dest) in downstream or tuple(dest)==origin:
                break
            current = world.retrieve_tile(*dest)
            if not current or current.terrain.value not in {"WATER","OCEAN"}:
                break
            downstream.add(tuple(dest))
        if not downstream:
            continue
        paths = [[origin,start]]
        seen = blocked | {origin,start}
        for path in paths:
            head = world.retrieve_tile(*path[-1])
            for t in world.get_neighbors(*path[-1]):
                point = (t.x,t.y)
                if point in seen or t.metadata.get("terrace",0)>head.metadata.get("terrace",0):
                    continue
                if point in downstream:
                    path = path+[point]
                    routes.append(dict(path=[list(p) for p in path], original=source.metadata["flow_to"]))
                    for a,b in zip(path,path[1:]):
                        cell=world.retrieve_tile(*a)
                        cell.metadata["flow_to"]=list(b)
                        if a!=origin:
                            mark(state,"channel",*a,tick+36)
                    return
                if len(path)<6 and len(paths)<32 and t.metadata.get("flooded") and not t.metadata.get("flow_to"):
                    paths.append(path+[point])
                    seen.add(point)


def reconcile_routes(world, tick):
    state = world.ecology.get("planet", {})
    for route in list(state.get("routes", [])):
        cells = [world.retrieve_tile(*p) for p in route["path"]]
        if all(t and t.metadata.get("flooded") for t in cells[1:-1]) and cells[-1] and cells[0]:
            for t in cells[1:-1]:
                mark(state,"channel",t.x,t.y,tick+36)
            continue
        for i,t in enumerate(cells[:-1]):
            if t and t.metadata.get("flow_to")==route["path"][i+1]:
                if i==0:
                    t.metadata["flow_to"]=route["original"]
                else:
                    t.metadata.pop("flow_to",None)
                    state.get("marks",{}).pop(f"channel:{t.x},{t.y}",None)
        state["routes"].remove(route)


def erode(world, tile, bank, tick, level, upstream):
    # Repeated inundation lowers the spill point. The saved base tile remains
    # available when a seasonal channel dries and bridges retain their override.
    state = world.ecology.setdefault("planet", {})
    x,y = tile.x,tile.y
    if level < .25 and upstream is None and tile.metadata.get("soil_moisture",.5)<.18:
        if (13*x+7*y)%5 == 0:
            mark(state,"silt",x,y,tick+48)
            if tick>=state.get("next_dry",0):
                record(world,tick,"drought",MESSAGES["drought"],x,y)
                state["next_dry"] = tick+get_calendar_control().ticks_per_day
    if level<=bank["threshold"] or (upstream and not upstream.metadata.get("flooded")):
        return
    if tile.metadata.get("cut_channel"):
        mark(state,"channel",x,y,tick+36)
        if not tile.metadata.get("flow_to") and tick%120==0:
            divert(world,tile,tick)
        return
    if (x*31+y*7+(world.seed or 0))%7:
        return
    bank["wear"] = bank.get("wear",0)+1
    if bank["wear"] < 12 or tick<state.get("next_cut",0):
        return
    if any((x,y) in s.footprint for s in world.structures.values()) or any(
            a.active and (a.x,a.y)==(x,y) for a in world.entities.values()):
        return
    bank["threshold"] = max(.32,bank["threshold"]-.35)
    tile.metadata.update(cut_channel=True,spill_threshold=bank["threshold"])
    mark(state,"channel",x,y,tick+36)
    divert(world,tile,tick)
    state["next_cut"] = tick+240
    record(world,tick,"channel",MESSAGES["channel"],x,y)


def daily(world, state, tick, cal, day):
    marks = state.setdefault('marks', {})
    seed = (world.seed or 0) + cal.day*7919
    trees, peaks, vents = [], [], []
    for node in world.resources.values():
        if node.resource_type != ResourceType.TREE or node.visual_state != "standing" or node.is_reserved(tick):
            continue
        tile = world.retrieve_tile(node.x,node.y)
        if not tile:
            continue
        born = tile.metadata.setdefault("tree_day",cal.day)
        if cal.day-born >= 90+(node.x*13+node.y*7)%120:
            fell(node,tick)
            tile.metadata["tree_day"] = cal.day
            mark(state,"mulch",node.x,node.y,tick+day*3)
        elif tile.metadata.get("soil_moisture",.5)<.18 and not tile.metadata.get("flooded"):
            trees.append(tile)
    # Inspect only one region for geological activity per day.
    if world.chunks:
        chunk = list(world.chunks.values())[cal.day % len(world.chunks)]
        for tile in chunk.tiles.values():
            biome = tile.metadata.get("biome")
            if biome and (tile.x*19+tile.y*11)%13==0:
                mark(state,biome,tile.x,tile.y,tick+day*2)
            if tile.metadata.get("flow_to"):
                dest = world.retrieve_tile(*tile.metadata["flow_to"])
                if dest and tile.metadata.get("terrace",0)>dest.metadata.get("terrace",0):
                    mark(state,"falls",tile.x,tile.y,tick+day*len(world.chunks))
            if tile.terrain.value == "VOLCANIC":
                vents.append(tile)
            elif tile.terrain.value == "MOUNTAIN":
                peaks.append(tile)
    # One seed per region pass. Keep clear of travelled and occupied tiles.
    if cal.season.value=="SPRING" and cal.day%3==0 and world.chunks and len(world.resources)<world.width*world.height//3:
        parents = [r for r in world.resources.values() if r.resource_type==ResourceType.TREE and r.growth>=.9 and not r.depleted]
        if parents:
            parent = parents[seed%len(parents)]
            for t in world.get_neighbors(parent.x,parent.y,include_diagonals=True):
                if t.metadata.get("biome") in {"desert","volcanic","snowland"} or not t.walkable or t.terrain.value not in {"GRASS","FOREST","MEADOW"} or t.metadata.get("foot_traffic",0) or t.metadata.get("soil_moisture",.5)<.3:
                    continue
                if any((r.x,r.y)==(t.x,t.y) for r in world.resources.values()) or any(
                        (t.x,t.y) in s.footprint or (t.x,t.y)==s.entrance for s in world.structures.values()):
                    continue
                if any(e.active and e.distance_squared_to(t.x,t.y)<=2 for e in world.entities.values()):
                    continue
                world.add_resource(ResourceNode(id=uuid5(NAMESPACE_URL,f"seed:{seed}:{t.x},{t.y}"),
                    resource_type=ResourceType.TREE,x=t.x,y=t.y,capacity=parent.capacity,
                    quantity=.05,growth=.06,growth_per_tick=.18/day,regeneration_per_tick=parent.capacity/day,
                    visual_state="sapling",variant=parent.variant,state_changed_tick=tick))
                t.metadata["tree_day"]=cal.day
                break
    if trees and cal.temperature_c>25 and cal.weather.value=="CLEAR" and cal.day%5==0:
        disturb(world,tick,"wildfire",trees[seed%len(trees)])
    if vents and cal.day%17==0:
        disturb(world,tick,"eruption",vents[seed%len(vents)])
    if peaks:
        peak = peaks[seed%len(peaks)]
        if cal.day%13==0:
            disturb(world,tick,"quake",peak)
        elif peak.metadata.get("soil_moisture",0)>.85:
            disturb(world,tick,"landslide",peak)
    if cal.day%7==0 and world.width and world.height:
        x,y = seed%world.width,(seed//17)%world.height
        world.weather_patches[:] = [p for p in world.weather_patches if p["expires"]>tick]
        if len(world.weather_patches)<16:
            world.weather_patches.append(dict(x=x,y=y,radius=8,weather="SNOW" if cal.temperature_c<=0 else "RAIN",intensity=.95,expires=tick+max(24,day//5)))
            record(world,tick,"storm",MESSAGES["storm"],x,y)
    residents = [a for a in world.entities.values() if a.active and a.kind==EntityKind.AGENT]
    vacancy = state.setdefault("vacancy",{})
    for stale in vacancy.keys()-world.structures.keys():
        del vacancy[stale]
    for s in world.structures.values():
        if s.completed and s.structure_type.value=="ROAD":
            tile = world.retrieve_tile(s.x,s.y)
            if tile:
                last = tile.metadata.setdefault("last_traffic_tick",tick)
                if tick-last>=day*14:
                    s.condition=max(0,s.condition-5)
                    mark(state,"moss",s.x,s.y,tick+day*2)
            continue
        if not s.completed or s.structure_type.value not in {"SHELTER","TENT","STORAGE","WORKBENCH"}:
            continue
        key = str(s.id)
        if s.resident_ids or any(a.distance_squared_to(s.x,s.y)<=16 for a in residents):
            vacancy.pop(key,None)
            marks.pop(f"moss:{s.x},{s.y}",None)
            continue
        age = cal.day-vacancy.setdefault(key,cal.day)
        if age>=10:
            s.condition=max(0,s.condition-2)
            mark(state,"moss",s.x,s.y,tick+day*2)
            if age==10:
                record(world,tick,"ruin",MESSAGES["ruin"],s.x,s.y)
    packs = {}
    for animal in world.entities.values():
        if animal.kind!=EntityKind.ANIMAL or not animal.active:
            continue
        species = animal.metadata.get("species")
        if species=="wolf":
            pack = animal.metadata.setdefault("pack",[animal.x//12,animal.y//12])
            home = packs.setdefault(tuple(pack),(animal.x,animal.y))
            animal.metadata.update(home_x=home[0],home_y=home[1])
        if species=="bear" and world.caves:
            cave=min(world.caves.values(),key=lambda c:animal.distance_squared_to(c["x"],c["y"]))
            if animal.distance_squared_to(cave["x"],cave["y"])<=144:
                animal.metadata.update(home_x=cave["x"],home_y=cave["y"],den=True)
