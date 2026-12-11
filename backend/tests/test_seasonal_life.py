from types import SimpleNamespace as NS
import pytest
from app.application.services import seasonal_life as seasons
from app.application.services.food_life import grow_crop
from app.application.services.navigation_service import NavigationService
from app.domain.models.calendar import Season, WeatherType
from app.domain.models.structure import StructureType
from app.domain.models.world import World
from tests.test_inventions import setup


def calendar(season='SUMMER',day=1):
    return NS(season=Season(season),day=day,hour=12,temperature_c=18,
              weather=WeatherType.CLEAR,weather_intensity=0)


@pytest.mark.parametrize('season,kind,inventory,action',[
    ('SPRING',StructureType.FARM,{},'tend'),
    ('SUMMER',StructureType.FARM,{},'harvest'),
    ('AUTUMN',StructureType.WORKBENCH,{'raw_fish':2},'preserve'),
    ('WINTER',StructureType.CAMPFIRE,{'wood':2},'fuel'),
    ('SUMMER',StructureType.STORAGE,{'food':8},'market'),
])
def test_season_work_saved_mid_task_and_material_accounting(season,kind,inventory,action):
    w,a,_,d,s,inv=setup('drying')
    s.structure_type=kind
    s.market_stall=action=='market'
    s.fuel=0
    s.inventions={'drying':{}}
    s.crop_food=6 if action=='harvest' else 0
    inv.items=inventory.copy()
    cal=calendar(season)
    assert seasons.advance(d,w,a,1,cal,[])
    restored=World.model_validate_json(w.model_dump_json())
    d._repository.save(restored)
    a=restored.entities[str(a.id)]; s=restored.structures[str(s.id)]; inv=restored.inventories[str(a.id)]
    for tick in (2,2,3,3):
        seasons.advance(d,restored,a,tick,cal,[])
    assert len(restored.seasonal_events)==1
    assert restored.seasonal_events[0]['kind']==action
    if action=='harvest': assert inv.items['food']==6 and s.crop_food==0
    if action=='preserve': assert inv.items=={'raw_fish':1,'dried_fish':1}
    if action=='fuel': assert inv.items=={'wood':1} and s.fuel==4
    if action=='market': assert inv.items=={'food':4} and s.stockpile.items=={'food':4}
    if action=='tend': assert s.planted and s.seasonal_tended_day==1


def test_weather_damage_deduplicated_and_bridge_reopens_only_after_repair(monkeypatch):
    w,a,_,d,s,inv=setup('drying')
    s.structure_type=StructureType.BRIDGE
    s.condition=45
    cal=calendar(); cal.weather=WeatherType.RAIN; cal.weather_intensity=1
    monkeypatch.setattr(seasons,'calendar_at_tick',lambda tick:cal)
    seasons.advance_world(w,1)
    assert s.condition==33 and s.crossing_closed
    assert NavigationService._structure_blocks(w,s.x,s.y)
    seasons.advance_world(w,2)
    assert s.condition==33
    w=World.model_validate_json(w.model_dump_json()); s=w.structures[str(s.id)]
    seasons.advance_world(w,3)
    assert s.crossing_closed and s.condition==33
    s.condition=70
    seasons.advance_world(w,4)
    assert not s.crossing_closed
    assert not NavigationService._structure_blocks(w,s.x,s.y)


def test_crop_stress_reduces_real_yield():
    w,a,_,d,s,inv=setup('irrigation')
    s.crop_kind='vegetables'; s.crop_stress=1; s.crop_growth=.999
    grow_crop(w,s,1,calendar())
    assert s.crop_food==3


def test_hunger_interrupts_without_spending_resources():
    w,a,_,d,s,inv=setup('drying')
    s.inventions={'drying':{}}; inv.items={'raw_fish':1}
    cal=calendar('AUTUMN')
    assert seasons.advance(d,w,a,1,cal,[])
    a.needs.hunger=70
    assert not seasons.advance(d,w,a,2,cal,[])
    assert inv.items=={'raw_fish':1} and 'seasonal_task' not in a.metadata


def test_empty_harvest_and_full_store_never_create_or_lose_items():
    w,a,_,d,s,inv=setup('drying'); s.structure_type=StructureType.FARM; s.crop_food=1; inv.items={}
    cal=calendar()
    seasons.advance(d,w,a,1,cal,[])
    s.crop_food=0
    seasons.advance(d,w,a,2,cal,[]); seasons.advance(d,w,a,3,cal,[])
    assert not inv.items
    s.structure_type=StructureType.STORAGE; s.stockpile.items={'stone':500}; inv.items={'food':8}
    for tick in (20,21,22): seasons.advance(d,w,a,tick,cal,[])
    assert inv.items=={'food':8}


def test_shortage_recovery_and_new_resident_persist(monkeypatch):
    from app.application.services.society_service import SocietyService
    w,a,b,d,s,inv=setup('drying')
    SocietyService(d._repository).advance_all(1)
    group=next(iter(w.groups.values()))
    # Use an existing citizen as the traveller, without spawning a free resident.
    group.member_ids.remove(b.id); b.group_id=None
    a.metadata['village_food_shortage']=True
    cal=calendar()
    monkeypatch.setattr(seasons,'calendar_at_tick',lambda tick:cal)
    for day in (1,2,3):
        cal.day=day; seasons.advance_world(w,day)
    assert sum(e['kind']=='food_shortage' for e in w.seasonal_events)==1
    a.metadata['village_food_shortage']=False
    for day in (4,5,6,7):
        cal.day=day; seasons.advance_world(w,day)
    assert b.group_id==group.id and b.id in group.member_ids
    restored=World.model_validate_json(w.model_dump_json())
    count=len(restored.seasonal_events)
    seasons.advance_world(restored,7)
    assert len(restored.seasonal_events)==count
    assert any(e['kind']=='food_recovery' for e in restored.seasonal_events)


def test_snowbound_road_reopens_when_snow_melts():
    w,a,b,d,s,inv=setup('drying'); s.structure_type=StructureType.ROAD
    tile=w.retrieve_tile(s.x,s.y); tile.metadata['snow_cover']=.95
    assert NavigationService._structure_blocks(w,s.x,s.y)
    tile.metadata['snow_cover']=.4
    assert not NavigationService._structure_blocks(w,s.x,s.y)


def test_work_waits_for_daylight_and_does_not_seed_autumn_roots_in_spring():
    w,a,b,d,s,inv=setup('drying'); s.structure_type=StructureType.FARM
    cal=calendar('SPRING'); cal.hour=22
    assert not seasons.advance(d,w,a,1,cal,[])
    cal.hour=12; s.crop_kind='roots'
    assert not seasons.advance(d,w,a,2,cal,[])
    assert not s.planted


def test_market_upgrade_costs_materials_once_and_survives_save():
    w,a,b,d,s,inv=setup('drying'); s.structure_type=StructureType.STORAGE
    inv.items={'wood':6,'fiber':4}
    cal=calendar()
    for tick in (1,2,3,3): seasons.advance(d,w,a,tick,cal,[])
    assert s.market_stall and not inv.items
    restored=World.model_validate_json(w.model_dump_json())
    assert restored.structures[str(s.id)].market_stall
    assert len([e for e in w.seasonal_events if e['kind']=='build_market'])==1


def test_market_upgrade_rechecks_materials_at_completion():
    w,a,b,d,s,inv=setup('drying'); s.structure_type=StructureType.STORAGE
    inv.items={'wood':6,'fiber':4}
    cal=calendar()
    seasons.advance(d,w,a,1,cal,[])
    inv.consume({'fiber':1})
    for tick in (2,3): seasons.advance(d,w,a,tick,cal,[])
    assert not s.market_stall
    assert inv.items=={'wood':6,'fiber':3}
    assert not any(e['kind']=='build_market' for e in w.seasonal_events)


def test_market_visitor_takes_real_stock_once():
    w,a,b,d,s,inv=setup('drying'); s.structure_type=StructureType.STORAGE
    s.market_stall=True; s.stockpile.items={'food':2}; inv.items.clear()
    a.needs.hunger=20
    for tick in (1,2,3,3): seasons.advance(d,w,a,tick,calendar(),[])
    assert inv.items=={'food':1} and s.stockpile.items=={'food':1}


def test_meeting_reservations_do_not_overlap_and_persist():
    from app.application.services.meeting_space import destination
    w,a,b,d,s,inv=setup('drying')
    first=destination(w,a,s)
    assert first is not None
    a.metadata['daily_appointment']={'destination':first}
    second=destination(w,b,s)
    assert second is not None and second != first
    restored=World.model_validate_json(w.model_dump_json())
    assert restored.entities[str(a.id)].metadata['daily_appointment']['destination']==first
