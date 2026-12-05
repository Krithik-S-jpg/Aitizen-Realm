from types import SimpleNamespace
from app.application.services.citizen_digest import memory_digest, event_digest
from app.player_life import panels


def episode(text, tick, importance=.5):
    return SimpleNamespace(id=str(tick), summary=text, tick=tick, importance=importance,
                           episode_type=SimpleNamespace(value='DISCOVERY'))


def test_memory_is_private_deduplicated_bounded_and_factual():
    world = SimpleNamespace(episodes={'mine':[episode('Found water', 1), episode('Found water', 2), episode('Saw wolf', 3, 1)], 'other':[episode('Private', 4)]})
    digest = memory_digest(world, 'mine', 2)
    assert digest == [{'tick':2, 'event':'Found water'}, {'tick':3, 'event':'Saw wolf'}]
    assert memory_digest(world, 'missing') == []


def test_away_panel_escapes_recorded_events_and_marks_types():
    e = SimpleNamespace(id='mine',metadata={})
    world = SimpleNamespace(episodes={'mine':[episode('<script>bad</script>', 2)]}, structures={}, social_bonds={}, seed=1)
    html = panels({'uid':'owner'}, world, e)
    assert '<script>bad</script>' not in html
    assert '&lt;script&gt;' in html
    assert 'data-kind="DISCOVERY"' in html
    assert '1 DISCOVERY' in html


def test_ai_monitor_requires_admin():
    from fastapi import FastAPI
    from starlette.testclient import TestClient
    from app.infrastructure.api.v1.entities import router
    app = FastAPI()
    app.include_router(router, prefix="/entities")
    assert TestClient(app).get('/entities/admin/ai-status').status_code == 401

