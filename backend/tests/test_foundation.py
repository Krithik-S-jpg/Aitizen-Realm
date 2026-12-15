import base64
import json
import zlib
from app.application.services.observatory import Neighborhood, census, measured, timings
from app.application.services.cave_service import CaveService
from app.application.services.regional_environment import adapt
from app.domain.models.calendar import get_calendar_control
from app.domain.models.world import World
from tests.test_cave_expeditions import crossing
from tests.test_community_routines import community


def test_index_matches_direct_distance_and_census_persists():
    world,a,b,*_=community()
    assert list(Neighborhood([a,b]).around(a,2))==[b]
    for day in range(40):
        measured("test",census,world,day*100,day)
    frames=world.ecology["census"]
    assert len(frames)==32 and timings()["test"]>=0
    rows=json.loads(zlib.decompress(base64.b64decode(frames[-1][-1])))
    assert sum(row[2] for row in rows)==frames[-1][2]
    assert World.model_validate_json(world.model_dump_json()).ecology["census"]==frames


def test_biome_waits_for_sustained_conditions():
    world,*_=community()
    tile=world.retrieve_tile(2,2)
    adapt(tile,0,28,.72,0)
    assert tile.metadata["biome"]=="tropical"
    adapt(tile,1,30,.1,0)
    assert tile.metadata["biome"]=="tropical"
    adapt(tile,1+2*get_calendar_control().ticks_per_day,30,.1,0)
    assert tile.metadata["biome"]=="desert"


def test_prepared_deep_mining_round_trip_with_restore():
    world,citizen,nav,d=crossing()
    world.caves={"test":dict(id="test",x=3,y=5,floor=[[0,0],[1,0]])}
    world.caves_initialized=True
    citizen.metadata["explored_caves"]=["test"]
    inv=world.inventories[str(citizen.id)]
    for item in ("lamp","rope","food","stone_pickaxe"):
        inv.add(item,1)
    service=CaveService(d._repository)
    service.enter(citizen.id,1)
    assert citizen.metadata["cave_depth"]==2
    service.advance_all(2)
    restored=World.model_validate_json(world.model_dump_json())
    d._repository.save(restored)
    for tick in range(3,34):
        service.advance_all(tick)
    actor=restored.entities[str(citizen.id)]
    assert not actor.metadata["in_cave"]
    assert "test:deep" in actor.metadata["explored_caves"]
    assert restored.inventories[str(actor.id)].items["ore"]>=1


def test_atlas_uses_only_public_counts_and_escapes_events():
    from app.player_replay import replay
    world,a,b,*_=community()
    assert not replay(world)
    a.metadata["secret"]="PRIVATE_ENTRY"
    world.legacies={"people":{str(b.id):{"diary":["PRIVATE_DIARY"]}},
                    "history":[{"day":1,"text":"<script>alert(1)</script>"}]}
    for day in range(1,35):
        census(world,day*100,day)
    page=replay(world)
    assert "PRIVATE_" not in page and str(a.id) not in page
    assert "<script>" not in page and "&lt;script&gt;" in page
    assert "realm-replay" in page and len(world.ecology["census"])==32
