from app.application.services.civic_life import exchange
from app.application.services.legacies import dawn
from app.application.services.human_life import profile
from app.domain.models.society import SocialGroup
from app.domain.models.world import World
from app.player_legacies import journal
from tests.test_community_routines import community


def settle(w, name, *people):
    group = SocialGroup(name=name, founder_id=people[0].id, member_ids=[e.id for e in people],
                        home_x=people[0].x, home_y=5, formed_at_tick=0)
    w.groups[str(group.id)] = group
    for actor in people:
        actor.group_id = group.id
    return str(group.id)


def test_diagonal_bank_is_a_drinking_destination():
    from types import SimpleNamespace as NS
    from unittest.mock import patch
    w,a,_,decisions,_ = community()
    water = NS(x=7, y=7, data={"terrain":"water"})
    bank = NS(x=6, y=6, data={"terrain":"grass", "walkable":True})
    tiles = w.entity_knowledge[str(a.id)].tiles
    with patch.dict(tiles, {"7,7":water, "6,6":bank}, clear=True):
        assert decisions._water_target(w,a) == {"x":6, "y":6, "purpose":"drink"}


def test_term_and_policy():
    w,a,b,*_ = community()
    key = settle(w,"Vale",a,b)
    profile(w,a)["character"]["reliability"] = 90
    a.metadata["village_food_shortage"] = True
    dawn(w,1,1)
    village = w.legacies["villages"][key]
    assert village["council"]["leader"] == str(a.id)
    assert "Food reserve" in journal(w,b)
    profile(w,b)["character"]["reliability"] = 99
    dawn(w,1440,2)
    assert village["council"]["leader"] == str(a.id)
    dawn(w,12000,8)
    assert village["council"]["leader"] == str(b.id)
    assert village["council"]["policy"] == "Exploration"
    b.active = False
    dawn(w,14000,9)
    assert "council" not in village


def test_trade_requires_contact_and_surplus():
    w,a,b,_,service = community()
    left = settle(w,"Vale",a)
    right = settle(w,"<Hill>",b)
    dawn(w,1,1)
    villages = w.legacies["villages"]
    villages[left].update(food=6,target=4)
    villages[right].update(food=0,target=4)
    x,y = w.inventories[str(a.id)], w.inventories[str(b.id)]
    x.add("food",6)
    y.add("wood",3)
    assert not exchange(service,w,a,b,1)
    b.x = 6
    assert exchange(service,w,b,a,2)
    assert x.items["food"] == 5 and y.items["food"] == 1
    assert x.items["wood"] == 1 and y.items["wood"] == 2
    assert not exchange(service,w,a,b,3)
    restored = World.model_validate_json(w.model_dump_json())
    assert "&lt;Hill&gt;" in journal(restored,restored.entities[str(a.id)])
    villages[left]["food"] = 4
    assert not exchange(service,w,a,b,100)
