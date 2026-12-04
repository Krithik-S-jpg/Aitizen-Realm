from types import SimpleNamespace
import pytest
from app.application.services.domestication import care,animal_tick,pack_transfer,initialize
from app.application.services.animal_service import AnimalService
from app.domain.models.entity import Entity,EntityKind
from app.domain.models.needs import NeedsState
from app.domain.models.inventory import Inventory
from app.domain.models.structure import Structure,StructureType
from app.domain.models.world import World
from app.domain.models.calendar import DayPhase
from tests.test_community_routines import community

CAL=SimpleNamespace(day=2,phase=DayPhase.DAY,weather_intensity=0)

def fixture(species='dog'):
    w,a,p,d,_=community()
    w.resources.clear()
    a.needs.hunger=a.needs.thirst=0
    animal=Entity(kind=EntityKind.ANIMAL,name='Animal',x=a.x+1,y=a.y,needs=NeedsState(),metadata=dict(species=species,sex='female',age_stage='adult',age_ticks=60*24,temperament='calm'))
    w.entities[str(animal.id)]=animal
    home=Structure(structure_type=StructureType.SHELTER,x=4,y=5,builder_id=str(a.id),progress=1,work_required=1)
    w.structures[str(home.id)]=home
    inv=w.inventories[str(a.id)]
    inv.items={'meat':12,'food':12,'wood':10,'fiber':5}
    return w,a,animal,d,home,inv


def test_trust_costs_food_and_builds_once_then_survives_save():
    w,a,pet,d,home,inv=fixture()
    for tick in range(1,34,8):
        assert care(d,w,a,tick,[])
    assert pet.metadata['owner_id']==str(a.id)
    assert pet.metadata['trust']==50
    assert home.animal_habitat['capacity']==4
    assert inv.items['wood']==2
    restored=World.model_validate_json(w.model_dump_json())
    assert restored.entities[str(pet.id)].metadata['owner_id']==str(a.id)
    before=inv.items.copy()
    assert not care(d,w,a,33,[])
    assert inv.items==before


def test_care_keeps_last_ration_and_rejects_predators():
    w,a,pet,d,home,inv=fixture('wolf')
    assert not care(d,w,a,1,[])
    pet.metadata['species']='dog'
    inv.items={'meat':1}
    assert not care(d,w,a,9,[])
    assert inv.items=={'meat':1}


@pytest.mark.parametrize('species,product',[('chicken','eggs'),('sheep','wool'),('goat','milk')])
def test_healthy_fed_adults_produce_once_with_real_storage(species,product):
    w,a,pet,d,home,inv=fixture(species)
    pet.metadata.update(owner_id=str(a.id),domestic_home_id=str(home.id),last_birth_tick=0)
    pet.x,pet.y=home.entrance
    home.animal_habitat={'capacity':4}
    service=AnimalService(d._repository)
    assert animal_tick(service,w,pet,1,CAL)
    animal_tick(service,w,pet,1,CAL)
    animal_tick(service,w,pet,2,CAL)
    assert home.stockpile.items=={product:1}
    pet.needs.hunger=90
    animal_tick(service,w,pet,3,SimpleNamespace(day=10,phase=DayPhase.DAY,weather_intensity=0))
    assert home.stockpile.items=={product:1}


def test_dog_warns_owner_and_does_not_attack():
    w,a,pet,d,home,inv=fixture()
    pet.metadata['owner_id']=str(a.id)
    wolf=Entity(kind=EntityKind.ANIMAL,name='Wolf',x=pet.x+2,y=pet.y,metadata={'species':'wolf'},needs=NeedsState())
    w.entities[str(wolf.id)]=wolf
    animal_tick(AnimalService(d._repository),w,pet,1,CAL)
    assert a.metadata['wildlife_warning']['source']==str(pet.id)
    assert wolf.needs.health==100


def test_pack_transfer_conserves_material_and_respects_capacity():
    w,a,pet,d,home,inv=fixture('donkey')
    inv.items={'wood':40}
    w.inventories[str(pet.id)]=Inventory(capacity=40,items={'stone':35})
    pack_transfer(w,pet,a,1)
    assert inv.items['wood']==35
    assert w.inventories[str(pet.id)].carried==40
    pack_transfer(w,pet,a,1)
    assert inv.items['wood']==35
    store=Structure(structure_type=StructureType.STORAGE,x=4,y=5,builder_id=str(a.id),progress=1,work_required=1)
    w.structures[str(store.id)]=store
    pack_transfer(w,pet,a,9)
    assert store.stockpile.carried==10 and w.inventories[str(pet.id)].carried==30


def test_new_species_spawn_once_without_overwriting_entities():
    w,a,pet,d,home,inv=fixture()
    w.seed=72
    initialize(w)
    count=len(w.entities)
    initialize(w)
    assert len(w.entities)==count
    assert len([e for e in w.entities.values() if e.metadata.get('species')=='donkey'])==2


def test_exhausted_donkey_rests_without_teleporting():
    w,a,pet,d,home,inv=fixture('donkey')
    pet.metadata['owner_id']=str(a.id)
    pet.needs.energy=10
    a.x+=6
    before=(pet.x,pet.y)
    animal_tick(AnimalService(d._repository),w,pet,1,CAL)
    assert (pet.x,pet.y)==before and pet.needs.energy==12


def test_curious_stray_approaches_food_without_free_trust():
    w,a,pet,d,home,inv=fixture()
    pet.x=a.x+4
    animal_tick(AnimalService(d._repository),w,pet,1,CAL)
    assert pet.x==a.x+3
    assert not pet.metadata.get('owner_id') and not pet.metadata.get('trust')


def test_full_habitat_does_not_assign_fifth_animal():
    w,a,pet,d,home,inv=fixture()
    home.animal_habitat={'capacity':0,'feed':0}
    pet.metadata.update(owner_id=str(a.id),trust=60)
    care(d,w,a,1,[])
    assert not pet.metadata.get('domestic_home_id')


def test_births_inherit_caretaker_and_obey_pen_capacity():
    w,a,pet,d,home,inv=fixture('sheep')
    pet.metadata.update(owner_id=str(a.id),domestic_home_id=str(home.id),mate_id='father')
    home.animal_habitat={'capacity':2}
    service=AnimalService(d._repository)
    service._give_birth(w,pet,'sheep',service._life_history['sheep'],20)
    children=[e for e in w.entities.values() if e.metadata.get('mother_id')==str(pet.id)]
    assert len(children)==1
    assert children[0].metadata['owner_id']==str(a.id)
    assert children[0].metadata['age_stage']=='young'
    service._give_birth(w,pet,'sheep',service._life_history['sheep'],21)
    assert len([e for e in w.entities.values() if e.metadata.get('mother_id')==str(pet.id)])==1


def test_bonded_satiated_animal_does_not_drain_caretaker_food():
    w,a,pet,d,home,inv=fixture()
    pet.metadata.update(owner_id=str(a.id),trust=70)
    pet.needs.hunger=0
    before=inv.items.copy()
    for tick in range(1,81):
        care(d,w,a,tick,[])
    assert inv.items==before
    pet.needs.hunger=30
    assert care(d,w,a,81,[])
    assert pet.needs.hunger==5
    assert inv.items['meat']<before['meat']


def test_partial_spawn_retries_without_replacing_existing_animals():
    w,a,pet,d,home,inv=fixture()
    w.seed=72
    tiles=[t for c in w.chunks.values() for t in c.tiles.values()]
    for t in tiles:
        t.walkable=False
    w.retrieve_tile(1,1).walkable=True
    initialize(w,0)
    assert not w.ecology.get('domestic_species_initialized')
    ids=list(w.ecology['domestic_introduced'])
    assert len(ids)==1
    first=w.entities[ids[0]]
    first.name='Preserve my name'
    first.active=False
    for t in tiles:
        t.walkable=True
    initialize(w,59)
    assert len(w.ecology['domestic_introduced'])==1
    initialize(w,60)
    assert len(w.ecology['domestic_introduced'])==8
    assert w.ecology['domestic_species_initialized']
    assert w.entities[ids[0]] is first and not first.active
    assert first.name=='Preserve my name'
