"""Persistent animal care, local trust, finite products and pack transport."""
from uuid import uuid5, NAMESPACE_URL
from app.domain.models.entity import Entity, EntityKind
from app.domain.models.needs import NeedsState
from app.domain.models.inventory import Inventory
from app.application.services.family_service import adult
from app.application.services.community_routines import safe
from app.domain.models.calendar import get_calendar_control

SPECIES = {'dog','chicken','sheep','goat','donkey'}
FEED = {'dog':('cooked_meat','cooked_fish','dried_fish','meat'), 'default':('food','fruit')}


def initialize(world, tick=0):
    if world.ecology.get('domestic_species_initialized') or world.seed is None:
        return
    if tick < world.ecology.get('domestic_spawn_retry_tick',0):
        return
    world.ecology['domestic_spawn_retry_tick']=tick+60
    introduced=world.ecology.setdefault('domestic_introduced',[])
    occupied={(e.x,e.y) for e in world.entities.values()} | {p for s in world.structures.values() for p in s.footprint}
    cells=sorted((t.x,t.y) for c in world.chunks.values() for t in c.tiles.values()
                 if t.walkable and t.terrain.value in {'GRASS','MEADOW'} and (t.x,t.y) not in occupied
                 and not world.resources_at(t.x,t.y))
    # Two of each species in suitable loaded habitat, never on a building.
    for index,species in enumerate(('dog','chicken','sheep','donkey')):
        for sex in ('female','male'):
            identifier=uuid5(NAMESPACE_URL,f'domestic:{world.seed}:{species}:{sex}')
            if str(identifier) in introduced or str(identifier) in world.entities:
                if str(identifier) not in introduced:
                    introduced.append(str(identifier))
                continue
            if not cells:
                return
            position=cells.pop((world.seed+index*17+(sex=='male')*7)%len(cells))
            introduced.append(str(identifier))
            world.entities[str(identifier)]=Entity(id=identifier,kind=EntityKind.ANIMAL,name=f'Stray {species}',x=position[0],y=position[1],needs=NeedsState(),
                metadata=dict(species=species,sex=sex,age_ticks=60*24,age_days=60,age_stage='adult',state='idle',move_cadence=2))
    world.ecology['domestic_species_initialized']=True


def care(decisions,world,actor,tick,threats):
    if threats or not adult(actor) or not safe(actor,tick) or actor.needs.hunger>=35 or actor.needs.thirst>=35 or actor.metadata.get('community_task') or actor.metadata.get('invention_task') or any(actor.metadata.get(k) for k in ('indoors','underwater','in_cave','aboard')):
        return False
    if tick<actor.metadata.get('animal_care_next',0):
        return False
    actor.metadata['animal_care_next']=tick+8
    inv=world.inventories.get(str(actor.id))
    if not inv:
        return False
    animals=[a for a in world.entities.values() if a.active and a.kind==EntityKind.ANIMAL and a.metadata.get('species') in SPECIES and a.distance_squared_to(actor.x,actor.y)<=4 and a.metadata.get('owner_id',str(actor.id))==str(actor.id)]
    for animal in sorted(animals,key=lambda a:(-float(a.needs.hunger if a.needs else 0),str(a.id))):
        if not animal.needs:
            continue
        species=animal.metadata['species']
        # Established companions do not consume rations merely to raise trust.
        if animal.metadata.get('owner_id') and animal.needs.hunger < 15:
            continue
        last=animal.metadata.get('last_care',-10000)
        if tick-last<8:
            continue
        food=next((f for f in FEED.get(species,FEED['default']) if inv.items.get(f,0)>=2),None)
        if not food:
            continue
        inv.consume({food:1})  # Keep the citizen's last ration.
        animal.needs.hunger=max(0,animal.needs.hunger-25)
        animal.needs.health=min(100,animal.needs.health+1)
        animal.metadata['last_care']=tick
        bonds=animal.metadata.setdefault('care_bonds',{})
        bonds[str(actor.id)]=min(100,bonds.get(str(actor.id),0)+10)
        animal.metadata['trust']=bonds[str(actor.id)]
        animal.metadata.setdefault('temperament',('calm','curious','shy')[animal.id.int%3])
        threshold=70 if animal.metadata['temperament']=='shy' else 50
        if not animal.metadata.get('owner_id') and bonds[str(actor.id)]>=threshold:
            animal.metadata['owner_id']=str(actor.id)
            animal.name=f"{actor.name}'s {species}"[:80]
        actor.metadata.update(state='care_young',last_decision_reason=f'Feeding and caring for {animal.name}')
        if animal.metadata.get('owner_id'):
            homes=[s for s in world.structures.values() if s.completed and s.structure_type.value in {'SHELTER','TENT','FARM'} and actor.distance_squared_to(*s.entrance)<=4]
            home=next((s for s in homes if s.animal_habitat and sum(a.active and a.metadata.get('domestic_home_id')==str(s.id) for a in world.entities.values())<s.animal_habitat.get('capacity',4)),None)
            if home is None and homes and inv.has({'wood':8,'fiber':4}):
                home=next((s for s in homes if not s.animal_habitat),None)
                if home:
                    inv.consume({'wood':8,'fiber':4})
                    home.animal_habitat=dict(capacity=4,feed=0,built_tick=tick,owner_id=str(actor.id))
            if home and not animal.metadata.get('domestic_home_id'):
                animal.metadata['domestic_home_id']=str(home.id)
            home=world.structures.get(animal.metadata.get('domestic_home_id',''))
            if home and actor.distance_squared_to(*home.entrance)<=4 and inv.items.get(food,0)>=3 and home.animal_habitat.get('feed',0)<8:
                inv.consume({food:2})
                feed=home.animal_habitat.setdefault('supplies',{})
                feed[food]=feed.get(food,0)+2
                home.animal_habitat['feed']=sum(feed.values())
        return True
    return False


def pack_transfer(world,animal,owner,tick):
    if animal.metadata.get('species')!='donkey' or animal.metadata.get('age_stage')!='adult' or animal.distance_squared_to(owner.x,owner.y)>2 or tick-animal.metadata.get('last_pack_tick',-8)<8:
        return
    cargo=world.inventories.setdefault(str(animal.id),Inventory(capacity=40))
    own=world.inventories.get(str(owner.id))
    if not own:
        return
    stores=[s for s in world.structures.values() if s.completed and s.structure_type.value=='STORAGE' and owner.distance_squared_to(*s.entrance)<=2 and animal.distance_squared_to(*s.entrance)<=4]
    source,destination=(cargo,stores[0].stockpile) if stores else (own,cargo)
    if not stores and ((own.carried<30 and own.items.get("grain",0)<6) or animal.needs.energy<45):
        return
    budget=10
    for item,amount in list(source.items.items()):
        if not stores and item not in {'wood','stone','ore','clay','fiber','wool','grain','flour'}:
            continue
        accepted=destination.add(item,min(amount,budget)) if budget>0 else 0
        if accepted:
            source.consume({item:accepted})
            budget-=accepted
    animal.metadata.update(last_pack_tick=tick,pack_load=cargo.carried,pack_capacity=cargo.capacity)


def animal_tick(service,world,animal,tick,calendar):
    if animal.metadata.get('species') not in SPECIES:
        return False
    if animal.metadata.get('domestic_tick')==tick:
        return True
    animal.metadata['domestic_tick']=tick
    animal.metadata.setdefault('temperament',('calm','curious','shy')[animal.id.int%3])
    owner=world.entities.get(animal.metadata.get('owner_id',''))
    if not animal.needs:
        return False
    if not owner or not owner.active:
        # Curious strays investigate a nearby safe citizen carrying suitable food.
        feeders=[p for p in world.entities.values() if p.active and p.kind==EntityKind.AGENT and adult(p) and safe(p,tick)
                 and animal.distance_squared_to(p.x,p.y)<=16 and not p.metadata.get('indoors')
                 and any(world.inventories.get(str(p.id),Inventory()).items.get(f,0)>=2 for f in FEED.get(animal.metadata['species'],FEED['default']))]
        if feeders and animal.needs.health>=60:
            feeder=min(feeders,key=lambda p:animal.distance_squared_to(p.x,p.y))
            if animal.distance_squared_to(feeder.x,feeder.y)>2:
                service._step_toward(world,animal,feeder.x,feeder.y,'regroup',tick)
            else:
                animal.metadata['state']='idle'
            return True
        return False
    species=animal.metadata['species']
    animal.metadata['owner_name']=owner.name
    home=world.structures.get(animal.metadata.get('domestic_home_id',''))
    needs=animal.needs
    if tick-animal.metadata.get('last_care',tick)>get_calendar_control().ticks_per_day*2:
        animal.metadata['trust']=max(0,animal.metadata.get('trust',50)-.05)
    if needs.thirst>40 and service._drink_or_seek_water(world,animal,service.PROFILES[species],tick):
        return True
    if home and animal.distance_squared_to(*home.entrance)<=4 and needs.hunger>=20:
        supply=home.animal_habitat.setdefault('supplies',{})
        food=next((f for f in FEED.get(species,FEED['default']) if supply.get(f,0)>=1),None)
        if food:
            supply[food]-=1
            home.animal_habitat['feed']=sum(supply.values())
            needs.hunger=max(0,needs.hunger-25)
            animal.metadata['last_care']=tick
            animal.metadata['state']='feed'
            return True
    if needs.hunger>35 and species!='dog' and service._forage(world,animal,service.PROFILES[species],tick):
        return True
    if needs.hunger>65:
        return False  # Hungry animals retain their normal survival behavior.
    healthy=needs.health>=75 and needs.hunger<35 and needs.thirst<40 and animal.metadata.get('age_stage')=='adult'
    day=calendar.day
    if healthy and home and animal.distance_squared_to(*home.entrance)<=4:
        product='eggs' if species=='chicken' and animal.metadata.get('sex')=='female' else 'wool' if species=='sheep' else 'milk' if species=='goat' and animal.metadata.get('sex')=='female' and tick-animal.metadata.get('last_birth_tick',-100000)<get_calendar_control().ticks_per_day*10 else None
        interval=5 if product=='wool' else 1
        if product and day-animal.metadata.get('last_product_day',day-interval)>=interval:
            if home.stockpile.add(product,1)==1:
                animal.metadata.update(last_product_day=day,last_product=product)
    if species=='dog':
        threats=[e for e in world.entities.values() if e.active and e.kind==EntityKind.ANIMAL and e.metadata.get('species') in {'wolf','bear','boar'} and animal.distance_squared_to(e.x,e.y)<=36]
        if threats and animal.distance_squared_to(owner.x,owner.y)<=64:
            danger=min(threats,key=lambda e:animal.distance_squared_to(e.x,e.y))
            owner.metadata['wildlife_warning']={'expires':tick+8,'x':danger.x,'y':danger.y,'source':str(animal.id)}
            animal.metadata.update(state='alert',warning='Barking at nearby danger',owner_name=owner.name)
            return True
        animal.metadata.pop('warning',None)
    if species=='donkey':
        pack_transfer(world,animal,owner,tick)
    storm=calendar.weather_intensity>=.7
    rest=needs.energy<35 or calendar.phase.value=='NIGHT' or storm
    target=home.entrance if home and (rest or species not in {'dog','donkey'}) else (owner.x,owner.y)
    if needs.energy<25:
        needs.energy=min(100,needs.energy+2)
        animal.metadata['state']='rest'
        return True
    if animal.distance_squared_to(*target)>2:
        cargo=world.inventories.get(str(animal.id))
        moved=service._step_toward(world,animal,*target,'return_home' if rest else 'follow_parent',tick)
        if moved:
            needs.energy=max(0,needs.energy-.3-(cargo.carried/40 if cargo else 0))
        return True
    animal.metadata['state']='rest' if rest else 'idle'
    if rest:
        needs.energy=min(100,needs.energy+1)
    return True
