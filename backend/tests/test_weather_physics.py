from app.application.services.world_generator import WorldGenerator
from app.application.services.hydrology import advance as flood
from app.application.services.regional_environment import advance as climate
from app.application.services.weather_physics import advance
from app.domain.models.calendar import calendar_at_tick, WeatherType, Season, CalendarControl, configure_calendar_control, reset_calendar_control
from app.domain.models.world import TerrainType, World
from app.domain.models.resource import ResourceNode, ResourceType
from app.domain.models.structure import Structure, StructureType


def test_flood_spreads_beyond_first_bank_but_not_through_high_ridge():
    world = WorldGenerator.generate_flat_world(16,16)
    world.resources.clear()
    water = world.retrieve_tile(4,4)
    water.terrain,water.walkable = TerrainType.WATER,False
    for y in range(16):
        world.retrieve_tile(7,y).metadata['terrace'] = 4
    rain = calendar_at_tick(0).model_copy(update={'season':Season.SPRING,'weather':WeatherType.RAIN,'weather_intensity':1,'temperature_c':15})
    for tick in range(25):
        flood(world,tick,rain)
    assert world.retrieve_tile(6,4).metadata['flooded']
    assert not world.retrieve_tile(8,4).metadata.get('flooded')
    saved = World.model_validate_json(world.model_dump_json())
    assert saved.hydrology == world.hydrology


def test_snow_thaws_to_wet_ground_and_cannot_accumulate_in_warm_weather():
    configure_calendar_control(0,CalendarControl(ticks_per_day=12))
    try:
        world = WorldGenerator.generate_flat_world(16,16)
        cold = calendar_at_tick(0).model_copy(update={'weather':WeatherType.SNOW,'weather_intensity':1,'temperature_c':-10})
        climate(world,12,cold)
        tile = world.retrieve_tile(8,8)
        snow = tile.metadata['snow_cover']
        assert snow > 0
        warm = cold.model_copy(update={'temperature_c':30,'weather':WeatherType.CLEAR})
        climate(world,24,warm)
        assert tile.metadata['snow_cover'] < snow
        assert tile.metadata['snowmelt'] > 0
        snapshot = world.model_dump_json()
        climate(world,24,warm)
        assert world.model_dump_json() == snapshot
    finally:
        reset_calendar_control()


def test_floating_logs_follow_flow_and_reservations_are_preserved():
    world = WorldGenerator.generate_flat_world(16,16)
    world.resources.clear()
    for x in range(3,6):
        tile = world.retrieve_tile(x,3)
        tile.terrain = TerrainType.WATER
        tile.metadata['flow_to'] = [x+1,3]
    log = ResourceNode(resource_type=ResourceType.LOG,x=3,y=3,quantity=10,capacity=10)
    world.resources[str(log.id)] = log
    advance(world,12)
    assert (log.x,log.y) == (4,3)
    advance(world,12)
    assert log.x == 4
    log.reserved_by,log.reservation_expires_at = 'citizen',48
    advance(world,24)
    assert log.x == 4


def test_weather_damage_and_warning_survive_restore_without_duplicate_damage():
    world = WorldGenerator.generate_flat_world(16,16)
    site = Structure(structure_type=StructureType.SHELTER,x=4,y=4,builder_id='test',work_required=1,progress=1)
    world.structures[str(site.id)] = site
    world.retrieve_tile(4,4).metadata.update(flood_depth=.4,snow_cover=.9)
    advance(world,12)
    assert site.condition < 100
    restored = World.model_validate_json(world.model_dump_json())
    before = restored.model_dump_json()
    advance(restored,12)
    assert before == restored.model_dump_json()
    assert restored.ecology['weather_physics']['alerts'][0]['title'] == 'Deep snow'
