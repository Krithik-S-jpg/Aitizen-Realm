import pytest
from app.application.services.world_generator import WorldGenerator
from app.application.services.settlement_layout import refresh
from app.application.services.construction_service import ConstructionService
from app.domain.models.structure import Structure, StructureType


def test_court_and_paths_preserve_world_and_reserve_open_space():
    world = WorldGenerator.generate_flat_world(16,16)
    world.resources.clear()
    for kind,x,y in [(StructureType.CAMPFIRE,8,8),(StructureType.SHELTER,4,8)]:
        site = Structure(structure_type=kind,x=x,y=y,builder_id='test',work_required=1,footprint_version=2)
        site.apply_work(1)
        world.structures[str(site.id)] = site
    refresh(world)
    assert world.retrieve_tile(8,8).metadata['settlement_square']
    assert world.retrieve_tile(5,8).metadata['settlement_path']
    assert len(world.structures)==2
    with pytest.raises(ValueError,match='square'):
        ConstructionService.validate_space(world,StructureType.STORAGE,8,8)
    before = world.model_dump_json()
    refresh(world)
    assert world.model_dump_json()==before


def test_home_uses_one_nearby_court_instead_of_spokes_to_every_anchor():
    world = WorldGenerator.generate_flat_world(24, 16)
    world.resources.clear()
    for kind, x, y in [(StructureType.CAMPFIRE, 8, 8), (StructureType.CAMPFIRE, 20, 8), (StructureType.SHELTER, 4, 8)]:
        site = Structure(structure_type=kind, x=x, y=y, builder_id='test', work_required=1, footprint_version=2)
        site.apply_work(1)
        world.structures[str(site.id)] = site
    refresh(world)
    paths = [t for c in world.chunks.values() for t in c.tiles.values() if t.metadata.get('settlement_path')]
    assert paths and max(t.x for t in paths) <= 9


def test_blocked_door_does_not_emit_a_path():
    world = WorldGenerator.generate_flat_world(16, 16)
    world.resources.clear()
    for kind, x, y in [(StructureType.CAMPFIRE, 8, 8), (StructureType.SHELTER, 4, 8), (StructureType.STORAGE, 5, 8)]:
        site = Structure(structure_type=kind, x=x, y=y, builder_id='test', work_required=1, footprint_version=2)
        site.apply_work(1)
        world.structures[str(site.id)] = site
    refresh(world)
    assert not world.retrieve_tile(5, 8).metadata.get('settlement_path')


def test_workshop_delivery_path_and_outpost_road_without_square():
    world = WorldGenerator.generate_flat_world(24, 16)
    world.resources.clear()
    for kind, x, y in [(StructureType.WORKBENCH, 3, 5), (StructureType.STORAGE, 9, 5),
                       (StructureType.SHELTER, 16, 5), (StructureType.ROAD, 20, 5)]:
        site = Structure(structure_type=kind, x=x, y=y, builder_id='test', work_required=1, footprint_version=2)
        site.apply_work(1)
        world.structures[str(site.id)] = site
    refresh(world)
    assert world.retrieve_tile(4, 5).metadata.get('settlement_path')
    assert world.retrieve_tile(10, 5).metadata.get('settlement_path')
    assert world.retrieve_tile(17, 5).metadata.get('settlement_path')
    assert world.retrieve_tile(20, 5).metadata.get('settlement_path')
    assert not world.retrieve_tile(9, 5).metadata.get('settlement_path')
