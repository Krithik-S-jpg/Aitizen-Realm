"""Bounded daily census and process-local timing, independent of render polling."""
import base64
import json
import zlib
from collections import defaultdict, deque
from time import perf_counter_ns
from app.domain.models.entity import EntityKind

_timings = defaultdict(lambda: deque(maxlen=120))


def measured(name, fn, *args):
    start = perf_counter_ns()
    try:
        return fn(*args)
    finally:
        _timings[name].append(perf_counter_ns()-start)


def timings():
    return {name: round(sum(samples)/len(samples)/1e6, 3)
            for name,samples in _timings.items() if samples}


class Neighborhood:
    """Short-lived index for one nonmoving simulation phase."""
    def __init__(self, actors):
        self.cells = defaultdict(list)
        for actor in actors:
            self.cells[actor.x//6,actor.y//6].append(actor)

    def around(self, actor, radius):
        for x in range((actor.x-radius)//6,(actor.x+radius)//6+1):
            for y in range((actor.y-radius)//6,(actor.y+radius)//6+1):
                for other in self.cells.get((x,y),()):
                    if other.active and other.id!=actor.id and actor.distance_squared_to(other.x,other.y)<=radius**2:
                        yield other


def census(world, tick, day):
    frames = world.ecology.setdefault("census", [])
    if frames and frames[-1][0] == day:
        return
    cells = {}
    def cell(obj):
        return cells.setdefault((obj.x//8,obj.y//8),[0,0,0])
    population = homes = 0
    for e in world.entities.values():
        if e.active and e.kind == EntityKind.AGENT:
            cell(e)[0]+=1
            population+=1
    for site in world.structures.values():
        if site.completed:
            cell(site)[1]+=1
            homes+=1
    for node in world.resources.values():
        if node.resource_type.value=="TREE" and not node.depleted:
            cell(node)[2]+=1
    rows = [[x,y,*cells[x,y]] for x,y in sorted(cells)[:1024]]
    encoded = base64.b64encode(zlib.compress(json.dumps(rows,separators=(",",":")).encode(),1)).decode()
    frames.append([day,tick,population,homes,encoded])
    del frames[:-32]
    # Keep historical totals separate from the five-field map format.
    villages = world.legacies.get("villages", {})
    profiles = []
    for key, group in world.groups.items():
        village = villages.get(key, {})
        residents = sum(1 for uid in group.member_ids
                        if (actor := world.entities.get(str(uid))) and actor.active)
        profiles.append([
            group.name, residents, round(village.get("food", 0), 1),
            group.reserve_target, village.get("beds", 0),
            village.get("council", {}).get("policy", ""),
            len(village.get("knowledge", [])), len(village.get("partners", {})),
        ])
    profiles.sort(key=lambda row: (-row[1], row[0]))
    archive = world.ecology.setdefault("village_census", [])
    archive.append([day, len(profiles), profiles[:12]])
    del archive[:-32]
