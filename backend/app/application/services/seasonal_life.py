"""Persistent seasonal consequences and local, material-conserving work."""
from app.domain.models.calendar import calendar_at_tick
from app.domain.models.entity import EntityKind
from app.domain.models.memory import Episode, EpisodeType
from app.domain.models.navigation import MovementStatus
from app.application.services.community_routines import safe
from app.application.services.family_service import adult

PRIORITIES = {
    'SPRING': 'Tend seed beds and prepare for spring rain.',
    'SUMMER': 'Harvest ripe crops, fish and share surplus at the village meeting place.',
    'AUTUMN': 'Preserve food, deliver reserves and repair buildings before winter.',
    'WINTER': 'Keep fires supplied, use sheltered meeting places and avoid snowbound roads.',
}


def record(world, tick, kind, text, x, y, group=None):
    event = dict(tick=tick, kind=kind, text=text, x=x, y=y)
    from .legacies import witness
    witness(world, event, group)
    world.seasonal_events.append(event)
    del world.seasonal_events[:-120]
    if group:
        from app.application.services.village_service import record as village_record
        village_record(group, tick, text)
    for actor in world.entities.values():
        if actor.active and actor.kind == EntityKind.AGENT and actor.distance_squared_to(x,y) <= 64:
            episodes = world.episodes.setdefault(str(actor.id), [])
            episodes.append(Episode(entity_id=actor.id, tick=tick, x=x, y=y,
                episode_type=EpisodeType.ACTION_RESULT, summary=text[:500], importance=.7,
                details={'seasonal_event': kind}))
            del episodes[:-200]


def advance_world(world, tick):
    if world is None:
        return
    cal = calendar_at_tick(tick)
    state = world.seasonal_life
    # Reconcile repaired crossings every tick, without scanning terrain.
    for site in world.structures.values():
        if site.crossing_closed and site.condition >= 70:
            site.crossing_closed = False
            record(world,tick,'crossing_reopened','Repairs reopened the river crossing.',site.x,site.y)
    if state.get('day') == cal.day and state.get('season') == cal.season.value:
        return
    changed = state.get('season') != cal.season.value
    new_day = state.get('day') != cal.day
    state.update(day=cal.day, season=cal.season.value, priority=PRIORITIES[cal.season.value])
    for actor in world.entities.values():
        if actor.active and actor.kind == EntityKind.AGENT:
            actor.metadata['seasonal_priority'] = state['priority']
    if changed:
        for group in world.groups.values():
            record(world,tick,'season',cal.season.value.title()+': '+state['priority'],group.home_x,group.home_y,group)
    if not new_day:
        return
    for site in world.structures.values():
        if not site.completed:
            continue
        tile = world.retrieve_tile(site.x,site.y)
        if not tile:
            continue
        if site.structure_type.value in {'SHELTER','TENT','STORAGE','WORKBENCH'} and cal.weather.value in {'RAIN','SNOW'} and cal.weather_intensity >= .7:
            site.condition=max(0,site.condition-3)
        if site.structure_type.value == 'FARM':
            adverse = tile.metadata.get('flooded') or float(tile.metadata.get('soil_moisture',.5)) < .15
            site.crop_stress = min(1,site.crop_stress+.15) if adverse else max(0,site.crop_stress-.03)
            if adverse and site.crop_food > 0:
                lost = min(site.crop_food, site.crop_food*.15)
                site.crop_food -= lost
                record(world,tick,'crop_loss',f'Flood or drought damaged {lost:.1f} units of the standing harvest.',site.x,site.y)
        if site.structure_type.value == 'BRIDGE':
            if tile.metadata.get('flooded') or (cal.weather.value == 'RAIN' and cal.weather_intensity >= .7):
                site.condition = max(0,site.condition-12)
            if site.condition < 40 and not site.crossing_closed:
                site.crossing_closed = True
                record(world,tick,'crossing_closed','The damaged bridge is closed. Travellers must detour until it is repaired.',site.x,site.y)
    for group in world.groups.values():
        members = [e for e in world.entities.values() if e.active and e.id in group.member_ids]
        key = 'shortage:'+str(group.id)
        shortage = any(e.metadata.get('village_food_shortage') for e in members)
        days = state.get(key,0)+1 if shortage else 0
        previous = state.get(key,0)
        state[key] = days
        if days == 3:
            record(world,tick,'food_shortage','Food reserves have been low for three days. Residents are prioritizing harvests and supply deliveries.',group.home_x,group.home_y,group)
        elif previous >= 3 and not shortage:
            record(world,tick,'food_recovery','Food reserves recovered after the shortage.',group.home_x,group.home_y,group)
        # Existing ungrouped travellers may settle after three observed days nearby.
        for actor in world.entities.values():
            if not actor.active or actor.kind != EntityKind.AGENT or actor.group_id or not adult(actor):
                continue
            visit = actor.metadata.get('settlement_visit', {})
            if actor.distance_squared_to(group.home_x,group.home_y) > 25 or shortage:
                if visit.get('group') == str(group.id):
                    actor.metadata.pop('settlement_visit', None)
                continue
            if visit.get('group') != str(group.id):
                actor.metadata['settlement_visit'] = dict(group=str(group.id), day=cal.day)
            elif cal.day-visit['day'] >= 3:
                actor.group_id = group.id
                group.member_ids.append(actor.id)
                record(world,tick,'new_resident',actor.name+' settled here after spending several days nearby.',actor.x,actor.y,group)

    from .legacies import dawn
    dawn(world, tick, cal.day)

def release(world, actor, tick):
    task = actor.metadata.pop('seasonal_task',None)
    if task and task.get('owns_route'):
        plan = world.movement_plans.get(str(actor.id))
        if plan and plan.status == MovementStatus.MOVING:
            plan.status = MovementStatus.CANCELLED
    actor.metadata['seasonal_next_tick'] = tick+12


def advance(decisions, world, actor, tick, cal, threats, active=None):
    task = actor.metadata.get('seasonal_task')
    if active or threats or not adult(actor) or not safe(actor,tick) or actor.needs.hunger >= 40 or actor.needs.thirst >= 40 or actor.needs.energy < 45 or any(actor.metadata.get(k) for k in ('food_task','invention_task','daily_appointment','community_task','in_cave','underwater','aboard','indoors')) or (cal.weather.value in {'RAIN','SNOW'} and cal.weather_intensity >= .7):
        if task:
            release(world,actor,tick)
        return False
    inv = world.inventories.get(str(actor.id))
    known = world.entity_knowledge.get(str(actor.id))
    if not inv or not known:
        return False
    sites = sorted([s for s in world.structures.values() if s.completed and str(s.id) in known.structures and actor.distance_squared_to(s.x,s.y)<=144],key=lambda s:(actor.distance_squared_to(s.x,s.y),str(s.id)))
    season = cal.season.value
    from app.application.services.diet import foods
    edible = foods(actor)
    village = world.legacies.get("villages", {}).get(str(actor.group_id), {})
    reserve = village.get("tradition") == "Harvest reserve"
    if not task:
        if not 8 <= cal.hour < 17:
            return False
        if tick < actor.metadata.get('seasonal_next_tick',0):
            return False
        actor.metadata['seasonal_next_tick'] = tick+12
        site = None
        kind = None
        for s in sites:
            if s.market_stall and season != 'WINTER' and actor.needs.hunger >= 15 and inv.carried < inv.capacity and not any(inv.items.get(f,0) for f in edible) and any(s.stockpile.items.get(f,0)>=1 for f in edible):
                site,kind=s,'browse'
                break
            if season=='SUMMER' and s.structure_type.value=='STORAGE' and not s.market_stall and inv.has({'wood':6,'fiber':4}):
                site,kind=s,'build_market'
                break
            if (s.crossing_closed or (season=='AUTUMN' and s.condition<85)) and inv.items.get('wood',0)>=1:
                site,kind=s,'repair'
                break
            if season == 'SPRING' and s.structure_type.value == 'FARM' and s.crop_kind in {'wheat','vegetables'} and s.seasonal_tended_day != cal.day and not s.crop_food:
                site,kind = s,'tend'
                break
            if season in {'SUMMER','AUTUMN'} and s.structure_type.value == 'FARM' and s.crop_food > 0 and inv.capacity-inv.carried >= 1:
                site,kind = s,'harvest'
                break
            if season in {'AUTUMN','WINTER'} and s.structure_type.value == 'CAMPFIRE' and s.fuel < 12 and inv.items.get('wood',0)>=1:
                site,kind = s,'fuel'
                break
            if season == 'AUTUMN' and 'drying' in s.inventions and inv.items.get('raw_fish',0)>=1:
                site,kind = s,'preserve'
                break
            if s.structure_type.value=='STORAGE' and (reserve or season in {'SUMMER','AUTUMN','WINTER'}) and any(inv.items.get(f,0)>4 for f in ('food','fruit','bread','dried_fish','grain')):
                site,kind=s,'market' if season=='SUMMER' and s.market_stall else 'stockpile'
                break
            if s.market_stall and season in {'SPRING','SUMMER','AUTUMN'} and s.stockpile.carried > 0 and actor.metadata.get('market_served_day') != cal.day and not any(e.metadata.get('seasonal_task',{}).get('kind')=='serve' and e.metadata['seasonal_task'].get('site')==str(s.id) for e in world.entities.values()):
                site,kind=s,'serve'
                break
        if site is None:
            return False
        task = dict(site=str(site.id),kind=kind,expires=tick+48,progress=0,last_tick=-1,season=season)
        from app.application.services.meeting_space import destination
        point = destination(world,actor,site)
        if point is None:
            return False
        task['destination'] = point
        actor.metadata['seasonal_task'] = task
    site = world.structures.get(task['site'])
    if not site or not site.completed or tick>=task['expires'] or task['season']!=season:
        release(world,actor,tick)
        return False
    actor.metadata['last_decision_reason'] = season.title()+' work: '+task['kind']
    destination = tuple(task.get('destination',site.entrance))
    if (actor.x,actor.y) != destination:
        plan = world.movement_plans.get(str(actor.id))
        if task.get('owns_route') and plan and plan.status == MovementStatus.MOVING:
            return True
        try:
            decisions._navigation.plan(actor.id,*destination,tick)
            task['owns_route'] = True
            actor.metadata['state'] = 'move'
            return True
        except ValueError:
            release(world,actor,tick)
            return False
    if task['last_tick']==tick:
        return True
    task['last_tick']=tick
    task['progress']+=1
    actor.metadata['state']='craft'
    if task['progress'] < (8 if task['kind']=='serve' else 3):
        return True
    amount=0
    kind=task['kind']
    if kind=='serve':
        actor.metadata['market_served_day']=cal.day
    if kind=='tend' and site.seasonal_tended_day!=cal.day:
        site.seasonal_tended_day=cal.day
        site.crop_stress=max(0,site.crop_stress-.1)
        site.planted=True
        amount=1
    elif kind=='harvest':
        item='grain' if site.crop_kind=='wheat' else 'food'
        amount=inv.add(item,min(6,site.crop_food)) if site.crop_food>0 else 0
        site.crop_food-=amount
    elif kind=='repair' and inv.has({'wood':1}) and site.condition<90:
        inv.consume({'wood':1})
        site.condition=min(100,site.condition+10)
        amount=1
    elif kind=='build_market' and not site.market_stall and inv.has({'wood':6,'fiber':4}):
        inv.consume({'wood':6,'fiber':4})
        site.market_stall=True
        amount=1
    elif kind in {'market','stockpile'}:
        for item in ('food','fruit','bread','dried_fish','grain'):
            excess=max(0,inv.items.get(item,0)-4)
            accepted=site.stockpile.add(item,excess) if excess else 0
            if accepted:
                inv.consume({item:accepted})
                amount+=accepted
    elif kind=='browse':
        item=next((f for f in edible if site.stockpile.items.get(f,0)>=1),None)
        if item:
            amount=inv.add(item,1)
            if amount:
                site.stockpile.consume({item:amount})
    elif kind=='fuel' and inv.has({'wood':1}) and site.fuel<12:
        inv.consume({'wood':1})
        site.fuel+=4
        amount=1
    elif kind=='preserve' and inv.has({'raw_fish':1}) and 'drying' in site.inventions:
        inv.consume({'raw_fish':1})
        amount=inv.add('dried_fish',1)
    if amount:
        from .legacies import contribution
        contribution(world, actor, site, kind, amount)
        record(world,tick,kind,f'{actor.name}: {kind} completed at the {site.structure_type.value.lower()} ({amount:g}).',site.x,site.y)
    release(world,actor,tick)
    return True
