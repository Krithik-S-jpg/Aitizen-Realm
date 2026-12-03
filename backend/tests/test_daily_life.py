from types import SimpleNamespace
from app.application.services.daily_life import advance
from app.domain.models.calendar import WeatherType
from app.domain.models.structure import Structure, StructureType
from tests.test_community_routines import community


def fixture():
    world, actor, other, decisions, _ = community()
    home = Structure(structure_type=StructureType.SHELTER, x=4, y=5,
                     builder_id=str(actor.id), work_required=1, progress=1, bed_capacity=2, resident_ids=[str(actor.id)])
    world.structures[str(home.id)] = home
    actor.metadata["assigned_home_id"] = str(home.id)
    actor.needs.hunger = 25
    decisions._perception.observe(actor.id, 0)
    return world, actor, decisions, home


def test_breakfast_consumes_real_food_once_and_records_visit():
    world, actor, decisions, home = fixture()
    world.inventories[str(actor.id)].add("food", 3)
    calendar = SimpleNamespace(day=1, hour=7, weather=WeatherType.CLEAR, weather_intensity=0)
    assert advance(decisions, world, actor, 1, calendar, [])
    assert world.inventories[str(actor.id)].items["food"] == 2
    from app.domain.models.world import World
    world = World.model_validate_json(world.model_dump_json())
    decisions._repository.save(world)
    actor = world.entities[str(actor.id)]
    actor.needs.hunger = 25
    assert not advance(decisions, world, actor, 2, calendar, [])
    assert world.inventories[str(actor.id)].items["food"] == 2
    assert len(world.episodes[str(actor.id)]) >= 1


def test_storm_enters_only_at_home_door_and_leaves_when_clear():
    world, actor, decisions, home = fixture()
    storm = SimpleNamespace(day=1, hour=12, weather=WeatherType.RAIN, weather_intensity=1)
    assert (actor.x, actor.y) == home.entrance
    assert advance(decisions, world, actor, 1, storm, [])
    assert actor.metadata["indoors"]
    from app.application.services.danger_memory import sheltered
    assert sheltered(world, actor)
    clear = SimpleNamespace(day=1, hour=12, weather=WeatherType.CLEAR, weather_intensity=0)
    assert not advance(decisions, world, actor, 2, clear, [])
    assert not actor.metadata.get("indoors")


def test_urgent_needs_override_social_schedule():
    world, actor, decisions, home = fixture()
    actor.needs.thirst = 90
    calendar = SimpleNamespace(day=1, hour=7, weather=WeatherType.CLEAR, weather_intensity=0)
    assert not advance(decisions, world, actor, 1, calendar, [])
    assert "daily_appointment" not in actor.metadata
