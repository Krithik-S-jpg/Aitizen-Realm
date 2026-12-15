"""Bounded seasonal river simulation. Floods never replace underlying terrain."""
import heapq
import math

from app.domain.models.calendar import Season, WeatherType
from app.domain.models.world import TerrainType


def neighbors(x, y):
    return ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1))


def carve_river(world):
    """Carve one connected drainage channel to existing water in a new world."""
    tiles = [t for c in world.chunks.values() for t in c.tiles.values()]
    if not tiles or not any(t.terrain in {TerrainType.WATER, TerrainType.OCEAN} for t in tiles):
        return
    source = max(tiles, key=lambda t: (t.metadata.get("elevation", 0), -t.x, -t.y))
    start = (source.x, source.y)
    frontier, cost, parent = [(0, start)], {start: 0}, {start: None}
    outlet = None
    while frontier:
        score, pos = heapq.heappop(frontier)
        if score != cost[pos]:
            continue
        tile = world.retrieve_tile(*pos)
        if tile.terrain in {TerrainType.WATER, TerrainType.OCEAN}:
            outlet = pos
            break
        for nxt in neighbors(*pos):
            other = world.retrieve_tile(*nxt)
            if other is None:
                continue
            uphill = max(0, other.metadata.get("elevation", 0) - tile.metadata.get("elevation", 0))
            # Low-frequency channel preference encourages connected bends without
            # allowing the route to loop or override uphill drainage costs.
            bend = .35*(1+math.sin(nxt[0]*.31+math.sin(nxt[1]*.24)*2+(world.seed or 0)%31))
            candidate = score + 1 + bend + uphill * 100
            if candidate < cost.get(nxt, float("inf")):
                cost[nxt], parent[nxt] = candidate, pos
                heapq.heappush(frontier, (candidate, nxt))
    channel = set()
    while outlet is not None:
        channel.add(outlet)
        tile = world.retrieve_tile(*outlet)
        upstream = parent[outlet]
        if upstream is not None:
            world.retrieve_tile(*upstream).metadata["flow_to"] = list(outlet)
        if tile.terrain != TerrainType.OCEAN:
            tile.terrain, tile.walkable = TerrainType.WATER, False
            tile.metadata["river"] = True
        outlet = parent[outlet]
    # Occasional shallow side pockets vary a narrow channel's width.
    expanded = set(channel)
    for x,y in sorted(channel):
        center = world.retrieve_tile(x,y)
        center.metadata['water_depth'] = 1.0
        if (x*13+y*7+(world.seed or 0))%9 < 2:
            options = [world.retrieve_tile(*p) for p in neighbors(x,y) if p not in channel]
            options = [t for t in options if t and t.terrain not in {TerrainType.WATER,TerrainType.OCEAN}
                       and t.metadata.get('elevation',0) <= center.metadata.get('elevation',0)+.035]
            if options:
                bank = min(options,key=lambda t:(t.metadata.get('elevation',0),t.x,t.y))
                bank.terrain,bank.walkable = TerrainType.WATER,False
                bank.metadata.update(river=True,water_depth=.25,flow_to=[x,y])
                expanded.add((bank.x,bank.y))
        for nx,ny in neighbors(x,y):
            bank = world.retrieve_tile(nx,ny)
            if bank and (nx,ny) not in expanded:
                bank.metadata['riverbank'] = True
    world.resources = {k: r for k, r in world.resources.items() if (r.x, r.y) not in expanded}


def advance(world, tick, calendar):
    """Update only cached low banks once per tick; old worlds retain their terrain."""
    state = world.hydrology
    if tick <= state.get("tick", -1):
        return
    if "banks" not in state or state.get("chunk_count") != len(world.chunks) or state.get("version") != 2:
        banks = {}
        for bank in state.get("banks", []):
            tile = world.retrieve_tile(bank["x"], bank["y"])
            if tile is not None:
                tile.walkable = bank["walkable"]
        for chunk in world.chunks.values():
            for water in chunk.tiles.values():
                if water.terrain != TerrainType.WATER:
                    continue
                for x, y in neighbors(water.x, water.y):
                    tile = world.retrieve_tile(x, y)
                    if tile is None or not tile.walkable or tile.terrain not in {
                        TerrainType.SAND, TerrainType.GRASS, TerrainType.WETLAND,
                        TerrainType.SWAMP, TerrainType.MEADOW, TerrainType.DIRT,
                    }:
                        continue
                    rise = tile.metadata.get("elevation", 0) - water.metadata.get("elevation", 0)
                    terrace_rise = max(0,int(tile.metadata.get("terrace",0))-int(water.metadata.get("terrace",0)))
                    if rise <= 0.12 and terrace_rise <= 1:
                        banks[f"{x},{y}"] = {"x": x, "y": y, "walkable": tile.walkable,
                                                "threshold": 0.65 + max(0, rise) + terrace_rise*.5}
        # Connected floodplain, bounded to four bank steps. A high ridge cannot
        # flood a disconnected depression behind it just because it is low.
        frontier = [(b["threshold"], 1, (b["x"], b["y"])) for b in banks.values()]
        heapq.heapify(frontier)
        while frontier:
            threshold, distance, position = heapq.heappop(frontier)
            if distance >= 4:
                continue
            parent_tile = world.retrieve_tile(*position)
            for x, y in neighbors(*position):
                tile = world.retrieve_tile(x, y)
                if tile is None or not tile.walkable or tile.terrain.value not in {"SAND", "GRASS", "WETLAND", "SWAMP", "MEADOW", "DIRT"}:
                    continue
                rise = max(0, float(tile.metadata.get("elevation", 0))-float(parent_tile.metadata.get("elevation", 0)))
                terrace_rise = max(0, int(tile.metadata.get("terrace",0))-int(parent_tile.metadata.get("terrace",0)))
                candidate = threshold + .05 + rise*2 + terrace_rise*.5
                key = f"{x},{y}"
                if candidate <= 1.3 and candidate < banks.get(key, {}).get("threshold", float("inf")):
                    banks[key] = {"x":x,"y":y,"walkable":tile.walkable,"threshold":candidate,
                                  "parent":list(position)}
                    heapq.heappush(frontier,(candidate,distance+1,(x,y)))
        for bank in banks.values():
            bank["threshold"] = world.retrieve_tile(bank["x"],bank["y"]).metadata.get("spill_threshold",bank["threshold"])
        state["banks"] = sorted(banks.values(), key=lambda b:b["threshold"])
        state["version"] = 2
        state["chunk_count"] = len(world.chunks)
    target = {Season.SPRING: .55, Season.SUMMER: .2, Season.AUTUMN: .4, Season.WINTER: .25}[calendar.season]
    if calendar.weather == WeatherType.RAIN and calendar.temperature_c > 0:
        target += calendar.weather_intensity * .65
    level = float(state.get("level", .3))
    level += max(-.04, min(.06, target - level))
    bridges = {(s.x, s.y) for s in world.structures.values()
               if s.structure_type.value == "BRIDGE" and s.completed and s.condition > 0}
    from .living_planet import erode
    flooded = 0
    for bank in state["banks"]:
        tile = world.retrieve_tile(bank["x"], bank["y"])
        if tile is None:
            continue
        from app.application.services.editor_tools import local_weather
        local = local_weather(world, tile.x, tile.y, calendar, tick)
        local_target = {Season.SPRING: .55, Season.SUMMER: .2, Season.AUTUMN: .4, Season.WINTER: .25}[local.season]
        if local.weather == WeatherType.RAIN and local.temperature_c > 0:
            local_target += local.weather_intensity * .65
        # Saturated soil sheds runoff; thawing snow contributes for one soil interval.
        local_target += max(0, float(tile.metadata.get("soil_moisture", .5))-.8)*.35
        if tick-int(tile.metadata.get("soil_tick", -100)) < 12:
            local_target += float(tile.metadata.get("snowmelt", 0))*2
        bank_level = float(bank.get("level", state.get("level", .3)))
        bank_level += max(-.04, min(.06, local_target - bank_level))
        bank["level"] = round(bank_level, 4)
        upstream = world.retrieve_tile(*bank["parent"]) if "parent" in bank else None
        if tick % 24 == 0:
            erode(world, tile, bank, tick, bank_level, upstream)
        wet = bank_level > bank["threshold"] and (upstream is None or upstream.metadata.get("flooded",False))
        tile.metadata["flooded"] = wet
        tile.metadata["flood_depth"] = round(max(0, bank_level-bank["threshold"]),3) if wet else 0
        tile.metadata["flood_warning"] = "flooded" if wet else "rising_water" if bank_level > bank["threshold"]-.15 else "normal"
        tile.walkable = (not wet and bank["walkable"]) or (tile.x, tile.y) in bridges
        flooded += int(wet)
    from .living_planet import reconcile_routes
    reconcile_routes(world,tick)
    state.update(tick=tick, level=round(level, 4), flooded_tiles=flooded)
