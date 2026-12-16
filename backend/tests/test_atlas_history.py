import json
from html import unescape

from app.application.services.observatory import census
from app.domain.models.world import World
from app.player_replay import replay
from tests.test_civic_life import community, settle


def record(w):
    return json.loads(unescape(replay(w).split('data-record="', 1)[1].split('"', 1)[0]))


def test_profiles_are_historical_bounded_and_public():
    w,a,b,*_ = community()
    key = settle(w,"<Vale>",a,b)
    village = dict(food=8, beds=1, council=dict(policy="Housing", leader="PRIVATE"),
                   knowledge=["pottery"], partners={"other":{"name":"PRIVATE"}})
    w.legacies["villages"] = {key:village}
    w.legacies["history"] = [dict(day=1,id=1,text="Storm"), dict(day=2,id=2,text="Damage",cause=1)]
    census(w,1,1)
    village["food"] = 2
    census(w,2,1)
    census(w,3,2)
    restored = World.model_validate_json(w.model_dump_json())
    data = record(restored)
    assert data["events"][-1] == [2,"Damage",2,1]
    assert [sample[2][0][2] for sample in data["villages"]] == [8,2]
    assert "PRIVATE" not in replay(restored) and "<Vale>" not in replay(restored)
    for day in range(3,40):
        census(w,day*100,day)
    assert len(record(w)["villages"]) == 32


def test_old_maps_never_show_present_day_villages():
    w,a,*_ = community()
    census(w,1,1)
    w.ecology.pop("village_census")
    settle(w,"New village",a)
    assert record(w)["villages"] == []
