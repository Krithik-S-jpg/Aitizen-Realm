from types import SimpleNamespace
from unittest.mock import patch
import pytest
from app.application.services.inventions import advance, RECIPES
from app.application.services.world_secrets import initialize_invention_sites
from app.domain.models.calendar import WeatherType
from app.domain.models.structure import Structure, StructureType
from app.domain.models.world import World, TerrainType
from tests.test_community_routines import community

CAL = SimpleNamespace(weather=WeatherType.CLEAR,weather_intensity=0)

def setup(key="drying"):
    world,actor,pupil,decisions,_ = community()
    world.resources.clear()
    actor.needs.hunger = actor.needs.thirst = 0
    actor.needs.energy = 100
    kind = sorted(RECIPES[key]["sites"])[0]
    site = Structure(structure_type=StructureType(kind),x=4,y=5,builder_id=str(actor.id),work_required=1,progress=1,fuel=50)
    world.structures[str(site.id)] = site
    t=world.retrieve_tile(4,4)
    t.terrain=TerrainType.WATER
    t.metadata["river"]=True
    decisions._perception.observe(actor.id,0)
    inv=world.inventories[str(actor.id)]
    inv.items.clear()
    for item,n in RECIPES[key]["cost"].items():
        inv.add(item,n)
    return world,actor,pupil,decisions,site,inv

@pytest.mark.parametrize("key",list(RECIPES))
def test_experiment_costs_and_persistence(key):
    world,actor,pupil,d,site,inv=setup(key)
    # Already learned knowledge still costs materials to install at a new site.
    actor.metadata["inventions"]={key:{"source":"teacher"}}
    assert advance(d,world,actor,1,CAL,[])
    assert not inv.items
    assert advance(d,world,actor,1,CAL,[])
    assert actor.metadata["invention_task"]["progress"]==1
    restored=World.model_validate_json(world.model_dump_json())
    d._repository.save(restored)
    actor=restored.entities[str(actor.id)]
    for tick in range(2,7):
        assert advance(d,restored,actor,tick,CAL,[])
    assert key in restored.structures[str(site.id)].inventions
    assert len(restored.invention_history)==1
    assert restored.invention_history[0]["cost"]==RECIPES[key]["cost"]


def test_failure_consumes_materials_without_unlock_and_records_evidence():
    world,a,p,d,s,inv=setup()
    with patch("app.application.services.inventions.hashlib.sha256") as digest:
        digest.return_value.digest.return_value=bytes([255])*32
        for tick in range(1,7):
            advance(d,world,a,tick,CAL,[])
    assert "drying" not in a.metadata["inventions"]
    assert not s.inventions and not inv.items
    assert world.invention_history[-1]["outcome"]=="failed"
    assert world.invention_history[-1]["evidence"]


def test_teaching_needs_time_and_proximity_and_is_personal():
    world,a,p,d,s,inv=setup()
    a.metadata["inventions"]={"drying":{"source":"experiment"}}
    s.inventions["drying"]={"inventor":str(a.id)}
    for tick in range(1,4):
        advance(d,world,a,tick,CAL,[])
    assert p.metadata["inventions"]["drying"]["source"]==str(a.id)
    assert world.invention_history[-1]["outcome"]=="taught"


def test_drying_produces_edible_batch_once():
    world,a,p,d,s,inv=setup()
    p.active=False
    a.metadata["inventions"]={"drying":{}}
    s.inventions["drying"]={}
    inv.items={"raw_fish":1}
    for tick in range(1,7):
        advance(d,world,a,tick,CAL,[])
    advance(d,world,a,6,CAL,[])
    assert inv.items=={"dried_fish":1}
    d._needs.eat(a.id,1,"dried_fish")
    assert not inv.items


def test_survival_interrupts_paid_trial_without_free_refund():
    world,a,p,d,s,inv=setup()
    advance(d,world,a,1,CAL,[])
    a.needs.thirst=90
    assert not advance(d,world,a,2,CAL,[])
    assert not inv.items and not s.inventions
    assert world.invention_history[-1]["outcome"]=="interrupted"


def test_discovery_sites_added_once_to_old_world_and_persist():
    world,a,p,d,s,inv=setup()
    world.seed = 71
    initialize_invention_sites(world)
    count=len(world.ancient_sites)
    restored=World.model_validate_json(world.model_dump_json())
    initialize_invention_sites(restored)
    assert len(restored.ancient_sites)==count
    assert len([s for s in restored.ancient_sites.values() if s.get("invention")])==3


def test_mill_requires_flowing_water():
    world,a,p,d,s,inv=setup("mill")
    world.retrieve_tile(4,4).metadata.clear()
    assert not advance(d,world,a,1,CAL,[])
    assert inv.has(RECIPES["mill"]["cost"])


def test_insufficient_materials_and_child_cannot_start():
    world,a,p,d,s,inv=setup()
    inv.items.clear()
    assert not advance(d,world,a,1,CAL,[])
    assert not a.metadata.get('invention_task')
    for item,n in RECIPES['drying']['cost'].items():
        inv.add(item,n)
    from app.application.services.family_service import age_days
    # The canonical age field is read by stage(), not a cosmetic life-stage tag.
    a.metadata['age_days'] = 100
    a.metadata['invention_next_tick'] = 0
    assert not advance(d,world,a,30,CAL,[])


def test_journal_export_includes_failures_and_costs():
    world,a,p,d,s,inv=setup()
    from app.application.services.analytics_service import AnalyticsService
    from app.application.services.inventions import log
    log(world,a,1,'drying','failed',s,cost={'raw_fish':1})
    entry=AnalyticsService(d._repository).export()['invention_journal'][0]
    assert entry['citizen_id']==str(a.id) and entry['cost']=={'raw_fish':1}


@pytest.mark.parametrize('key,ingredients,output', [('pottery',{'clay':3,'wood':1},'clay_pot'),('nets',{'fiber':3},'fishing_net'),('mill',{'food':2},'meal')])
def test_invention_batches_consume_inputs(key,ingredients,output):
    world,a,p,d,s,inv=setup(key)
    p.active=False
    a.metadata['inventions']={key:{}}
    s.inventions[key]={}
    inv.items=ingredients.copy()
    for tick in range(1,7):
        advance(d,world,a,tick,CAL,[])
    assert inv.items=={output:1}


def test_real_decision_loop_can_start_experiment():
    world,a,p,d,s,inv=setup()
    p.active=False
    d.advance_all(1)
    assert a.metadata.get('invention_task',{}).get('key')=='drying'
    assert not inv.items


def test_irrigation_bonus_stops_without_adjacent_water():
    world,a,p,d,s,inv=setup('irrigation')
    s.inventions['irrigation']={}
    s.crop_growth=0
    d._needs.advance_all(1)
    irrigated=s.crop_growth
    s.inventions.clear()
    s.crop_growth=0
    d._needs.advance_all(2)
    assert irrigated == pytest.approx(s.crop_growth*1.3)
    baseline=s.crop_growth
    s.inventions['irrigation']={}
    world.retrieve_tile(4,4).terrain=TerrainType.GRASS
    s.crop_growth=0
    d._needs.advance_all(3)
    assert s.crop_growth==pytest.approx(baseline)
