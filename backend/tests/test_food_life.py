from types import SimpleNamespace
from app.application.services.food_life import advance, grow_crop
from app.domain.models.calendar import Season, WeatherType
from app.domain.models.structure import StructureType
from app.domain.models.world import World
from tests.test_inventions import setup

CAL = SimpleNamespace(season=Season.SPRING, temperature_c=16, weather=WeatherType.CLEAR, weather_intensity=0)

def work(w,a,d,start):
    for tick in range(start,start+3):
        assert advance(d,w,a,tick,CAL,[])

def test_grain_flour_bread_eaten_with_save_mid_batch():
    w,a,_,d,s,inv=setup('mill')
    inv.items={'grain':2}
    s.inventions={'mill':{}}
    assert advance(d,w,a,1,CAL,[])
    restored=World.model_validate_json(w.model_dump_json())
    d._repository.save(restored)
    a=restored.entities[str(a.id)]; s=restored.structures[str(s.id)]
    inv=restored.inventories[str(a.id)]
    for tick in (2,3,3):
        advance(d,restored,a,tick,CAL,[])
    assert inv.items=={'flour':2}
    assert len(restored.food_history)==1
    s.structure_type=StructureType.CAMPFIRE
    s.inventions={}
    fuel=s.fuel
    work(restored,a,d,11)
    assert inv.items=={'bread':1}
    assert s.fuel==fuel-1
    a.needs.hunger=30
    d._needs.eat(a.id,1,'bread')
    assert inv.carried==0 and a.needs.hunger<30

def test_lost_fuel_does_not_consume_ingredients():
    w,a,_,d,s,inv=setup('pottery')
    inv.items={'flour':2}
    advance(d,w,a,1,CAL,[])
    s.fuel=0
    advance(d,w,a,2,CAL,[])
    advance(d,w,a,3,CAL,[])
    assert inv.items=={'flour':2}

def test_harvest_and_delivery_conserve_supplies():
    w,a,_,d,s,inv=setup('mill')
    s.inventions={'mill':{}}
    from app.domain.models.structure import Structure
    farm=Structure(structure_type=StructureType.FARM,x=4,y=5,builder_id=str(a.id),progress=1,work_required=1,crop_kind='wheat',crop_food=12)
    w.structures[str(farm.id)]=farm
    d._perception.observe(a.id,0)
    inv.items={}
    work(w,a,d,1)
    assert inv.items=={'grain':6} and farm.crop_food==6
    s.structure_type=StructureType.STORAGE; s.inventions={}
    inv.items={'bread':6}
    work(w,a,d,11)
    assert inv.items=={'bread':4} and s.stockpile.items=={'bread':2}

def test_crop_seasons_and_duplicate_ticks():
    w,a,_,d,s,inv=setup('irrigation')
    s.crop_kind='wheat'; s.inventions={}
    grow_crop(w,s,1,CAL)
    growth=s.crop_growth
    grow_crop(w,s,1,CAL)
    assert growth>0 and s.crop_growth==growth
    winter=SimpleNamespace(season=Season.WINTER,temperature_c=-2)
    grow_crop(w,s,2,winter)
    assert s.crop_growth==0 and not s.planted
    summer=SimpleNamespace(season=Season.SUMMER,temperature_c=20)
    grow_crop(w,s,3,summer)
    assert not s.planted
    for tick in range(4,90):
        grow_crop(w,s,tick,CAL)
    assert s.crop_food==12

def test_storage_upgrade_costs_materials():
    w,a,_,d,s,inv=setup('mill')
    s.structure_type=StructureType.STORAGE
    inv.items={'wood':6,'stone':6}
    work(w,a,d,1)
    assert s.food_storage in {'granary','cellar'} and not inv.items


def test_food_job_yields_to_storm_without_consuming_batch():
    w,a,_,d,s,inv=setup('pottery')
    inv.items={'flour':2}
    advance(d,w,a,1,CAL,[])
    storm=SimpleNamespace(weather=WeatherType.RAIN,weather_intensity=1)
    assert not advance(d,w,a,2,storm,[])
    assert 'food_task' not in a.metadata and inv.items=={'flour':2}

def test_inventions_do_not_interrupt_food_job():
    from app.application.services.inventions import advance as invent
    w,a,_,d,s,inv=setup('mill')
    s.inventions={'mill':{}}; inv.items={'grain':2,'wood':6,'stone':4,'fiber':2}
    advance(d,w,a,1,CAL,[])
    assert not invent(d,w,a,2,CAL,[])
    assert 'food_task' in a.metadata and 'invention_task' not in a.metadata

def test_full_storage_keeps_delivered_food_with_carrier():
    w,a,_,d,s,inv=setup('mill')
    s.structure_type=StructureType.STORAGE; inv.items={'bread':6}
    s.stockpile.capacity=1; s.stockpile.items={'stone':1}
    work(w,a,d,1)
    assert inv.items=={'bread':6} and s.stockpile.items=={'stone':1}


def test_donkey_grain_requires_physical_arrival():
    from app.domain.models.entity import Entity, EntityKind
    from app.domain.models.inventory import Inventory
    w,a,_,d,s,inv=setup('mill')
    s.inventions={'mill':{}}; inv.items={}
    pet=Entity(kind=EntityKind.ANIMAL,name='Carrier',x=a.x+4,y=a.y,metadata={'species':'donkey','owner_id':str(a.id)})
    w.entities[str(pet.id)]=pet
    cargo=Inventory(capacity=40,items={'grain':2})
    w.inventories[str(pet.id)]=cargo
    for tick in range(1,4):
        advance(d,w,a,tick,CAL,[])
    assert inv.carried==0 and cargo.items=={'grain':2}
    pet.x=a.x+1
    work(w,a,d,11)
    assert inv.items=={'flour':2} and cargo.carried==0

def test_vegetarian_meals_exclude_fish():
    from app.application.services.diet import foods
    w,a,_,d,s,inv=setup('pottery')
    a.diet='vegetarian'
    inv.items={'raw_fish':1,'food':1}
    assert not advance(d,w,a,1,CAL,[])
    assert 'fish_stew' not in foods(a) and 'bread' in foods(a)
