from app.application.services.human_life import teach, experience, profile, milestone
from app.application.services.community_routines import complete_deliveries
from app.domain.models.society import SocialBond
from app.domain.models.world import World
from app.player_legacies import journal
from tests.test_community_routines import community


def test_apprenticeship_requires_trust_practice_and_real_lessons():
    w, a, b, _, _ = community()
    b.x = 6
    a.name = "<mentor>"
    a.skills["building"] = 20
    assert not teach(w,a,b,"building",1)
    w.social_bonds[f"{b.id}:{a.id}"] = SocialBond(source_id=b.id,target_id=a.id,trust=.5,familiarity=.5)
    for tick in (1,97,193):
        assert teach(w,a,b,"building",tick)
        assert not teach(w,a,b,"building",tick+1)
    experience(w,b,"exploration",199,True)
    experience(w,b,"building",200,True)
    experience(w,b,"building",201,True)
    assert profile(w,b)["course"]["practice"] == 1
    assert not profile(w,b)["course"].get("qualified")
    experience(w,b,"building",224,True)
    restored = World.model_validate_json(w.model_dump_json())
    html = journal(restored,restored.entities[str(b.id)])
    assert "Finished a building apprenticeship" in html and "&lt;mentor&gt;" in html
    assert "Finished a building apprenticeship" not in journal(w,a)


def test_expiry_and_survival():
    for hunger in (0,90):
        w,a,b,_,service = community()
        a.needs.hunger = hunger
        a.metadata["community_task"] = dict(kind="delivery",recipient_id=str(b.id),item="food",amount=2,created_tick=0,expires=16)
        complete_deliveries(service,w,16)
        assert profile(w,a)["character"]["reliability"] == (50 if hunger else 45)
        assert ("rivalry" in journal(w,b)) == (not hunger)


def test_successful_delivery_improves_reliability_once():
    w,a,b,decisions,service = community()
    w.inventories[str(a.id)].add("food",6)
    b.needs.hunger = 60
    service.advance_all(1)
    a.x = 6
    complete_deliveries(service,w,2)
    complete_deliveries(service,w,3)
    assert profile(w,a)["character"]["reliability"] == 53
    assert "brought the promised food" in journal(w,b)


def test_bounded_story():
    person = {}
    for i in range(100):
        milestone(person,i,str(i))
    assert len(person["biography"]) == 40
    assert person["biography"][0][1] == "0"
    assert person["biography"][-1][1] == "99"
