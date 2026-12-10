"""Seasonal crops and save-safe, material-conserving food appointments."""
from app.application.services.community_routines import safe
from app.application.services.family_service import adult
from app.application.services.inventions import water
from app.application.services.regional_environment import growth_factor
from app.domain.models.navigation import MovementStatus

CROPS = {
    'wheat': ({'SPRING'}, {'SPRING','SUMMER','AUTUMN'}, 'grain', 1.0),
    'vegetables': ({'SPRING','SUMMER'}, {'SPRING','SUMMER','AUTUMN'}, 'food', 1.0),
    'roots': ({'SUMMER','AUTUMN'}, {'SUMMER','AUTUMN'}, 'food', .8),
}
MEALS = {'bread':{'flour':2}, 'vegetable_stew':{'food':2}, 'fish_stew':{'raw_fish':1,'food':1}, 'custard':{'eggs':1,'milk':1}}


def grow_crop(world,site,tick,calendar):
    if site.last_crop_tick==tick:
        return
    site.last_crop_tick=tick
    planting,growing,_,speed=CROPS.get(site.crop_kind,CROPS['vegetables'])
    season=calendar.season.value
    if season=='WINTER':
        site.crop_growth=0
        site.planted=False
        return
    if site.crop_food>0:
        return
    if not site.planted:
        if season not in planting:
            return
        # The completed farm includes its first seed bed; subsequent crops
        # reserve seed from their own mature plants rather than yielding it.
        site.planted=True
    if season not in growing or calendar.temperature_c<=3:
        return
    irrigation=1.3 if 'irrigation' in site.inventions and water(world,site) else 1
    site.crop_growth=min(1,site.crop_growth+growth_factor(world.retrieve_tile(site.x,site.y))*speed*irrigation/72)
    if site.crop_growth>=1:
        site.crop_food=12*(1-site.crop_stress*.75)
        site.crop_growth=0
        site.planted=False


def record(world,actor,site,tick,action,amount):
    world.food_history.append(dict(tick=tick,citizen=actor.name,action=action,amount=amount,x=site.x,y=site.y))
    del world.food_history[:-100]


def release(world,actor,tick):
    task=actor.metadata.pop('food_task',None)
    if task and task.get('owns_route'):
        plan=world.movement_plans.get(str(actor.id))
        if plan and plan.status==MovementStatus.MOVING:
            plan.status=MovementStatus.CANCELLED
    actor.metadata['food_next_tick']=tick+8


def advance(decisions,world,actor,tick,calendar,threats,active=None):
    task=actor.metadata.get('food_task')
    if (calendar.weather.value in {'RAIN','SNOW'} and calendar.weather_intensity>=.7) or active or threats or not adult(actor) or not safe(actor,tick) or actor.needs.hunger>=40 or actor.needs.thirst>=40 or actor.needs.energy<45 or any(actor.metadata.get(k) for k in ('community_task','daily_appointment','invention_task','in_cave','underwater','aboard','indoors')):
        if task:
            release(world,actor,tick)
        return False
    known=world.entity_knowledge.get(str(actor.id))
    inv=world.inventories.get(str(actor.id))
    if not known or not inv:
        return False
    sites=sorted([s for s in world.structures.values() if s.completed and str(s.id) in known.structures and actor.distance_squared_to(s.x,s.y)<=144],key=lambda s:(actor.distance_squared_to(s.x,s.y),str(s.id)))
    mills=[s for s in sites if 'mill' in s.inventions and water(world,s,True)]
    fires=[s for s in sites if s.structure_type.value=='CAMPFIRE' and s.fuel>=1]
    stores=[s for s in sites if s.structure_type.value=='STORAGE']
    if not task:
        if tick<actor.metadata.get('food_next_tick',0):
            return False
        actor.metadata['food_next_tick']=tick+8
        site=None
        # Use the carrier's actual inventory; packed grain is collected only
        # when the donkey has physically reached the mill beside its owner.
        pack=next((e for e in world.entities.values() if e.active and e.metadata.get('species')=='donkey' and e.metadata.get('owner_id')==str(actor.id) and e.distance_squared_to(actor.x,actor.y)<=36 and world.inventories.get(str(e.id)) and world.inventories[str(e.id)].items.get('grain',0)>=2),None)
        if mills and (inv.items.get('grain',0)>=2 or pack):
            site=mills[0]
            task=dict(kind='mill',cost={'grain':2},output='flour',pack=str(pack.id) if pack else '')
        if not task and fires:
            for output,cost in MEALS.items():
                if inv.has(cost) and inv.items.get(output,0)<6 and (actor.diet!='vegetarian' or output!='fish_stew'):
                    site=fires[0]
                    task=dict(kind='cook',cost=cost.copy(),output=output)
                    break
        if not task and stores and any(inv.items.get(f,0)>4 for f in ('bread','food','eggs','milk','dried_fish','vegetable_stew','fish_stew','custard')):
            site=stores[0]
            task=dict(kind='deliver')
        if not task and mills and inv.items.get('grain',0)<2:
            site=next((s for s in sites if s.structure_type.value=='FARM' and s.crop_kind=='wheat' and s.crop_food>=2),None)
            if site:
                task=dict(kind='harvest')
        if not task:
            wanted=['flour'] if fires else []
            wanted+=['grain'] if mills else []
            wanted+=['eggs','milk','food','raw_fish'] if fires else []
            for source in sites:
                item=next((f for f in wanted if source.stockpile.items.get(f,0)>=2 and inv.items.get(f,0)<2),None)
                if item:
                    site=source
                    task=dict(kind='collect',item=item)
                    break
        if not task and stores and inv.has({'wood':6,'stone':6}):
            site=next((s for s in stores if not s.food_storage),None)
            if site:
                task=dict(kind='storage',cost={'wood':6,'stone':6},output='granary' if (site.x+site.y)%2 else 'cellar')
        if not task:
            return False
        task.update(site=str(site.id),expires=tick+64,progress=0,last_tick=-1)
        actor.metadata['food_task']=task
    site=world.structures.get(task['site'])
    if not site or not site.completed or tick>=task['expires']:
        release(world,actor,tick)
        return False
    if (actor.x,actor.y)!=site.entrance:
        plan=world.movement_plans.get(str(actor.id))
        if task.get('owns_route') and plan and plan.status==MovementStatus.MOVING:
            return True
        try:
            decisions._navigation.plan(actor.id,*site.entrance,tick)
            task['owns_route']=True
            actor.metadata.update(state='move',last_decision_reason='Carry food supplies to '+task['kind'])
            return True
        except ValueError:
            release(world,actor,tick)
            return False
    if task['last_tick']==tick:
        return True
    task['last_tick']=tick
    task['progress']+=1
    actor.metadata.update(state='cook' if task['kind']=='cook' else 'craft',last_decision_reason='Food work: '+task['kind'])
    if task['progress']<3:
        return True
    kind=task['kind']
    amount=0
    if kind=='harvest':
        amount=min(6,site.crop_food,inv.capacity-inv.carried)
        if amount>0:
            inv.add('grain',amount)
            site.crop_food-=amount
    elif kind=='collect':
        amount=min(6,site.stockpile.items.get(task['item'],0),inv.capacity-inv.carried)
        if amount>0:
            inv.add(task['item'],amount)
            site.stockpile.consume({task['item']:amount})
    elif kind=='deliver':
        for item in ('bread','food','eggs','milk','dried_fish','vegetable_stew','fish_stew','custard'):
            excess=max(0,inv.items.get(item,0)-4)
            accepted=site.stockpile.add(item,excess) if excess else 0
            if accepted:
                inv.consume({item:accepted})
                amount+=accepted
    else:
        if kind=='mill' and (not water(world,site,True) or 'mill' not in site.inventions):
            release(world,actor,tick)
            return False
        if kind=='mill' and not inv.has(task['cost']) and task.get('pack'):
            pack=world.entities.get(task['pack'])
            cargo=world.inventories.get(task['pack'])
            if pack and pack.active and pack.distance_squared_to(actor.x,actor.y)<=2 and cargo and cargo.has(task['cost']) and inv.capacity-inv.carried>=2:
                cargo.consume(task['cost'])
                inv.add('grain',2)
                pack.metadata['pack_load']=cargo.carried
        if not inv.has(task['cost']) or (kind=='cook' and site.fuel<1):
            release(world,actor,tick)
            return False
        output_amount=2 if kind=='mill' else 1
        if kind!='storage' and inv.capacity-inv.carried+sum(task['cost'].values())<output_amount:
            release(world,actor,tick)
            return False
        inv.consume(task['cost'])
        if kind=='storage':
            site.food_storage=task['output']
        else:
            inv.add(task['output'],output_amount)
            if kind=='cook':
                site.fuel-=1
        amount=output_amount
    if amount:
        record(world,actor,site,tick,task.get('output',kind),amount)
    release(world,actor,tick)
    return True
