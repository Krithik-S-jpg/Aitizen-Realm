from app.application.services import living_planet as planet
from app.application.services.decision_service import DecisionService
from app.application.services.legacies import life
from app.domain.models.calendar import calendar_at_tick
from app.domain.models.resource import ResourceNode, ResourceType
from app.domain.models.world import World, TerrainType
from tests.test_community_routines import community


def test_fire_spreads_once_then_rain_leaves_scars():
    w,a,b,*_=community()
    t=w.retrieve_tile(5,5)
    for n in w.get_neighbors(5,5):
        n.terrain=TerrainType.GRASS
        n.metadata["soil_moisture"]=.07
    tree=ResourceNode(resource_type=ResourceType.TREE,x=5,y=5,capacity=4,quantity=4)
    w.resources[str(tree.id)]=tree
    planet.disturb(w,0,"wildfire",t)
    assert tree.depleted and tree.visual_state=="fallen"
    assert (5,5) in DecisionService._threats(w,a)
    assert life(w,b)["mood"]=="alarmed"
    planet.advance(w,24,calendar_at_tick(24))
    planet.advance(w,24,calendar_at_tick(24))
    assert len(planet.hazards(w))==2
    w=World.model_validate_json(w.model_dump_json())
    for x,y,*_ in planet.hazards(w):
        w.retrieve_tile(x,y).metadata["surface_wetness"]=.9
    planet.advance(w,36,calendar_at_tick(36))
    assert not planet.hazards(w)
    assert w.retrieve_tile(5,5).metadata["scar_until"]>36


def test_erosion_requires_repeated_flooding_and_preserves_base():
    w,*_=community()
    t=w.retrieve_tile(2,3)
    w.seed=1
    base=t.terrain
    bank={"threshold":.7}
    for tick in range(0,288,24):
        planet.erode(w,t,bank,tick,1,None)
    assert t.terrain==base
    assert bank["threshold"]<.4
    assert t.metadata["cut_channel"]


def test_geology_and_history_survive_load():
    w,a,*_=community()
    w.resources.clear()
    planet.disturb(w,0,"quake",w.retrieve_tile(5,5))
    assert any(r.resource_type==ResourceType.ORE for r in w.resources.values())
    assert life(w,a)["mood"]=="shaken"
    restored=World.model_validate_json(w.model_dump_json())
    assert planet.scene(restored)==planet.scene(w)
    for i in range(200):
        planet.mark(w.ecology["planet"],"ash",i,0,i)
    assert len(planet.scene(w))<=108


def test_abandoned_home_recovers_after_a_visit():
    from tests.test_inventions import setup
    w,a,b,_,site,_ = setup("drying")
    a.x=b.x=11
    a.y=b.y=11
    state=w.ecology.setdefault("planet",{})
    cal=calendar_at_tick(0)
    for day in [1,11]:
        planet.daily(w,state,day*1800,cal.model_copy(update={"day":day}),1800)
    assert site.condition<100
    assert [site.x,site.y,"moss"] in planet.scene(w)
    a.x,a.y=site.x,site.y
    planet.daily(w,state,12*1800,cal.model_copy(update={"day":12}),1800)
    assert [site.x,site.y,"moss"] not in planet.scene(w)


def test_burn_zone_changes_actual_decisions_and_expires():
    w,a,b,d,_=community()
    planet.disturb(w,0,"wildfire",w.retrieve_tile(5,5))
    assert d.evaluate(a.id)[0].goal_type.value=="SEEK_SAFETY"
    planet.advance(w,96,calendar_at_tick(96))
    assert not planet.nearby(w,a)
    assert [5,5,"ash"] in planet.scene(w)


def test_forest_seed_and_old_tree_fall():
    w,*_=community()
    w.resources.clear()
    tree=ResourceNode(resource_type=ResourceType.TREE,x=2,y=2,capacity=4,quantity=4)
    w.add_resource(tree)
    state=w.ecology.setdefault("planet",{})
    cal=calendar_at_tick(0)
    planet.daily(w,state,1,cal.model_copy(update={"day":3}),1800)
    assert any(r.visual_state=="sapling" for r in w.resources.values())
    planet.daily(w,state,100,cal.model_copy(update={"day":240}),1800)
    assert tree.visual_state=="fallen"


def test_flood_bypass_survives_reload_and_drains():
    w,*_=community()
    w.structures.clear()
    for x in (1,2,3):
        river=w.retrieve_tile(x,1)
        river.terrain=TerrainType.WATER
        river.metadata.update(river=True,flow_to=[x+1,1],terrace=0)
        w.retrieve_tile(x,2).metadata.update(flooded=True,terrace=0)
    planet.divert(w,w.retrieve_tile(1,2),48)
    assert w.retrieve_tile(1,1).metadata["flow_to"]==[1,2]
    w=World.model_validate_json(w.model_dump_json())
    planet.reconcile_routes(w,49)
    assert w.retrieve_tile(2,2).metadata["flow_to"]==[2,1]
    w.retrieve_tile(2,2).metadata["flooded"]=False
    planet.reconcile_routes(w,50)
    assert w.retrieve_tile(1,1).metadata["flow_to"]==[2,1]
    assert "flow_to" not in w.retrieve_tile(1,2).metadata


def test_old_cave_veins_never_refill():
    from app.application.services.cave_service import CaveService
    cave=dict(x=1,y=2,features_version=1,floor=[[x,0] for x in range(8)],
              features={"3,0":dict(kind="ore",remaining=1),"7,0":dict(kind="ore",remaining=0)})
    CaveService._features(cave,2)
    assert cave["features"]["4,0"]["vein"]=="3,0"
    cave["features"]["4,0"]["remaining"]=0
    CaveService._features(cave,2)
    assert cave["features"]["4,0"]["remaining"]==cave["features"]["7,0"]["remaining"]==0
