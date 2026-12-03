"""Derived, non-destructive settlement courts and walkable doorway paths."""
from heapq import heappop, heappush
from app.application.services.terrain_elevation import can_step, level


def refresh(world):
    tiles = {(t.x,t.y):t for c in world.chunks.values() for t in c.tiles.values()}
    for tile in tiles.values():
        tile.metadata.pop('settlement_path',None)
        tile.metadata.pop('settlement_square',None)
    sites = sorted([s for s in world.structures.values() if s.completed], key=lambda s: str(s.id))
    blocked = {p for s in sites if s.structure_type.value not in {'ROAD','BRIDGE','CAMPFIRE','TORCH'} for p in s.footprint}
    blocked |= {(r.x,r.y) for r in world.resources.values() if not r.depleted and r.resource_type.value in {'TREE','STONE','ORE'}}
    anchors = sorted([s for s in sites if s.structure_type.value in {'WELL','CAMPFIRE'}],key=lambda s:str(s.id))
    courts = []
    for anchor in anchors:
        origin = (anchor.x,anchor.y)
        center = tiles.get(origin)
        if not center:
            continue
        court = set()
        for dx in range(-1,2):
            for dy in range(-1,2):
                p = (anchor.x+dx,anchor.y+dy)
                tile = tiles.get(p)
                if tile and tile.walkable and p not in blocked and level(tile)==level(center) and not tile.metadata.get('ramps'):
                    tile.metadata['settlement_square'] = True
                    court.add(p)
        if court:
            courts.append((origin, court))
    for home in sites:
        if home.structure_type.value not in {'SHELTER','TENT','STORAGE','WORKBENCH','FARM'}:
            continue
        start = home.entrance
        if start in blocked or start not in tiles or not tiles[start].walkable:
            continue
        goals = set().union(*(court for origin, court in courts if abs(start[0]-origin[0])+abs(start[1]-origin[1]) <= 16))
        # Workshops and fields get a direct delivery route to nearby storage.
        if home.structure_type.value in {'WORKBENCH', 'FARM'}:
            stores = [s for s in sites if s.structure_type.value == 'STORAGE'
                      and s.entrance not in blocked
                      and abs(start[0]-s.entrance[0])+abs(start[1]-s.entrance[1]) <= 16]
            if stores:
                goals = {min(stores, key=lambda s: (abs(start[0]-s.entrance[0])+abs(start[1]-s.entrance[1]), str(s.id))).entrance}
        if not goals:
            # Small outposts can join an existing road before they have a square.
            goals = {(s.x, s.y) for s in sites if s.structure_type.value in {'ROAD', 'BRIDGE'}
                     and abs(start[0]-s.x)+abs(start[1]-s.y) <= 16}
        goals.discard(start)
        if not goals:
            continue
        queue, parents = [(0, start)], {start:None}
        costs = {start: 0}
        visited = set()
        end = None
        while queue and len(visited)<512:
            cost, p = heappop(queue)
            if p in visited:
                continue
            visited.add(p)
            if p in goals:
                end = p
                break
            for q in ((p[0]-1,p[1]),(p[0]+1,p[1]),(p[0],p[1]-1),(p[0],p[1]+1)):
                tile = tiles.get(q)
                if q not in visited and q not in blocked and tile and tile.walkable and can_step(world,p,q):
                    next_cost = cost + (2 if tile.metadata.get('settlement_path') else 3)
                    if next_cost < costs.get(q, float('inf')):
                        parents[q] = p
                        costs[q] = next_cost
                        heappush(queue, (next_cost, q))
        while end is not None:
            tiles[end].metadata['settlement_path'] = True
            end = parents[end]
