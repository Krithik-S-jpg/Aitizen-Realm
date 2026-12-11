"""Bounded, save-safe reservations for outdoor appointments."""
def destination(world, actor, site):
    from app.application.services.navigation_service import NavigationService
    occupied = {(e.x,e.y) for e in world.entities.values() if e.active and e.id != actor.id}
    for e in world.entities.values():
        if e.id == actor.id:
            continue
        for key in ('seasonal_task','daily_appointment'):
            point = e.metadata.get(key,{}).get('destination')
            if point:
                occupied.add(tuple(point))
    x,y = site.entrance
    for dx,dy in ((0,0),(1,0),(0,1),(-1,0),(0,-1),(1,1),(-1,-1)):
        point = (x+dx,y+dy)
        tile = world.retrieve_tile(*point)
        if point not in occupied and tile and tile.walkable and not NavigationService._structure_blocks(world,*point):
            return list(point)
    return None
