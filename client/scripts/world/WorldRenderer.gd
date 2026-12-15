# WorldRenderer.gd
extends Node2D
class_name WorldRenderer

## Draws the backend's logical grid as a clean low-poly isometric world.
## Terrain and objects remain backend-owned; this node only projects them.

@export var tile_width: float = 64.0
@export var tile_height: float = 32.0
@export var slab_depth: float = 10.0
@export var chunk_size: int = 16
@export var visible_chunk_radius: int = 2

const TERRAIN_COLORS: Dictionary = {
	"grass": Color("6d9d63"),
	"dirt": Color("ae7950"),
	"stone": Color("89969b"),
	"water": Color("4ba2d2"),
	"forest": Color("4b8054"),
	"sand": Color("d9bc73"),
	"ocean": Color("2879ad"),
	"mountain": Color("65747b"),
	"desert": Color("c98d4c"),
	"tundra": Color("c8d6d2"),
	"wetland": Color("398b68"),
	"snow": Color("e8f0ed"),
	"ice": Color("8fd8e8"),
	"meadow": Color("7da76a"),
	"swamp": Color("396f5d"),
	"savanna": Color("c7a34e"),
	"volcanic": Color("443f43")
}
const FALLBACK_COLOR := Color("7fcf72")
const LEFT_EDGE_COLOR := Color("d58b48")
const RIGHT_EDGE_COLOR := Color("9a5128")
const HOVER_COLOR := Color(1.0, 1.0, 1.0, 0.32)
const SELECTED_COLOR := Color("fff2a8")
const NO_TILE := Vector2i(2147483647, 2147483647)
const ANIMATION_FPS := 24.0
const CitizenVisuals = preload("res://scripts/world/CitizenVisuals.gd")
const CITIZEN_AVATAR_ORDER := ["scout", "builder", "herbalist", "scholar", "cook", "miner", "fisher", "artisan"]
const CITIZEN_AQUATIC_ROWS := {"scout": 0, "builder": 4, "herbalist": 2, "scholar": 1, "cook": 7, "miner": 5, "fisher": 6, "artisan": 3}
const CITIZEN_AVATAR_TINTS: Dictionary = {
	"scout": Color("1fa9ad"), "builder": Color("d86835"),
	"herbalist": Color("6f9f45"), "scholar": Color("536bd5"),
	"cook": Color("b94750"), "miner": Color("d79b22"),
	"fisher": Color("389fd8"), "artisan": Color("8556c9")
}

var _tiles: Dictionary = {}
var _resources: Array = []
var _effect_resources: Dictionary = {}
var _structures: Array = []
var _road_cells: Dictionary = {}
var _flood_coordinates: Array[Vector2i] = []
var _surface_conditions: Dictionary = {}
var _surface_signature := 0
var _surface_coordinate := Vector2i.ZERO
var _snow_masks: Dictionary = {}

var _planet_rows: Array = []
var _planet_animated := false

func update_planet(rows: Array) -> void:
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.update_planet(rows)
	elif _planet_rows != rows:
		_planet_rows = rows
		_planet_animated = rows.any(func(row: Array) -> bool: return row[2] in ["wildfire","eruption","falls","fog","channel","quake","landslide"])
		queue_redraw()

func _draw_planet() -> void:
	var budget := 12 if _under_pressure or _draw_detail_level == 0 else 64
	for row: Array in _planet_rows:
		var pos := map_to_local(Vector2i(int(row[0]),int(row[1])))
		if not _is_on_screen(pos, 96.0):
			continue
		var kind := str(row[2])
		var phase := _visual_seconds + pos.x * .03
		match kind:
			"wildfire","eruption":
				_draw_fire_physics(pos,32.0)
				if _draw_detail_level > 0:
					_draw_fire_physics(pos+Vector2(9,-3),22.0)
				for i in range(2 if _draw_detail_level == 0 else 4):
					var age := fposmod(phase*.5+i*.25,1.0)
					_canvas().draw_circle(pos+Vector2(age*_wind_speed,-19-age*52),4+age*9,Color(.19,.16,.14,.44*(1-age)),true,-1,false)
				if kind == "eruption":
					for i in range(5):
						var u := fposmod(phase*.8+i*.21,1.0)
						var ember := pos+Vector2((i-2)*20*u, -165*u*(1-u))
						_canvas().draw_line(ember,ember+Vector2(1,4),Color("ff973d"),2.5)
			"quake","landslide":
				for i in range(5):
					var u := fposmod(phase*1.3+i*.22,1.0)
					var rock := pos+Vector2(i*7-14,u*26-12-absf(sin(u*TAU))*6)
					_canvas().draw_circle(rock,2+i%3,Color("695745"))
					_canvas().draw_circle(rock+Vector2(0,-4),3+u*6,Color(.8,.7,.55,.35*(1-u)))
				if kind == "quake":
					_canvas().draw_polyline(PackedVector2Array([pos+Vector2(-24,4),pos+Vector2(-4,-5),pos+Vector2(3,3),pos+Vector2(23,-5)]),Color("40362d"),2)
			"lightning":
				if not preload("res://scripts/ui/AtlasTheme.gd").reduced_motion:
					var bolt := PackedVector2Array([pos+Vector2(-16,-180),pos+Vector2(8,-98),pos+Vector2(-10,-101),pos])
					_canvas().draw_polyline(bolt,Color(.65,.78,1,.24),8)
					_canvas().draw_polyline(bolt,Color(.94,.96,1,.95),2)
			"forest","grassland","wetland","snowland","desert","tropical","volcanic":
				var hue := Color(str({"forest":"456039","grassland":"92ae53","wetland":"577f68","snowland":"deebf4","desert":"dcac61","tropical":"337841","volcanic":"723c32"}[kind]))
				for i in range(4):
					var p := pos+Vector2(i*5-8,sin(i)*4)
					_canvas().draw_line(p,p+Vector2(i-2,-4-i),hue,2)
			"tracks":
				for i in range(4):
					_canvas().draw_circle(pos+Vector2(i*4-7,i%2*4-2),1.55,Color(.25,.22,.17,.52))
			"fog":
				_canvas().draw_set_transform(pos+Vector2(18*sin(phase*.35),0),0,Vector2(3,.55))
				_canvas().draw_circle(Vector2.ZERO,31,Color(.82,.91,.94,.12))
				_canvas().draw_set_transform(Vector2.ZERO)
			"falls":
				for i in range(6):
					var stream := pos+Vector2(i*3-8,fposmod(phase*42+i,9.0))
					_canvas().draw_line(stream,stream+Vector2(0,14),Color(.68,.92,1,.76),2)
					_canvas().draw_circle(stream+Vector2(0,16),2,Color(.89,.98,1,.55))
			"channel","silt":
				var color := Color(.17,.52,.63,.75) if kind=="channel" else Color(.65,.54,.35,.65)
				_canvas().draw_colored_polygon(_diamond_at(pos),color)
				if kind=="channel":
					var p := pos+Vector2(sin(phase)*8,2)
					_canvas().draw_line(p,p+Vector2(8,-3),Color(.8,.93,1,.65),1.4)
			_:
				var shade := Color("648449") if kind=="moss" else Color("55463b") if kind=="mulch" else Color("393432") if kind=="ash" else Color("817164")
				for i in range(3 if _draw_detail_level == 0 else 7):
					var p := pos+Vector2(sin(pos.y+i*4)*16,cos(i*2)*6)
					_canvas().draw_circle(p,2+i%4,Color(shade,.72))
					_canvas().draw_line(p-Vector2(2,2),p+Vector2(1,-3),Color(shade.lightened(.28),.6),1.5)
		budget-=1
		if budget<=0:
			break

func update_surface_conditions(rows: Array) -> void:
	var signature := hash(rows)
	if signature == _surface_signature:
		return
	_surface_signature = signature
	var previous_conditions := _surface_conditions
	_surface_conditions = {}
	for row: Array in rows:
		if row.size() == 4:
			_surface_conditions[Vector2i(int(row[0]),int(row[1]))] = Vector2(float(row[2]),float(row[3])).snappedf(.05 if _quality_detail_cap == 0 else .01)
	if previous_conditions == _surface_conditions:
		return
	if not _is_dynamic_layer:
		_terrain_mesh_dirty = true
		_rebuild_terrain_mesh()
	queue_redraw()
	for item: Node2D in _depth_items.values():
		item.queue_redraw()
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.update_surface_conditions(rows)

func _surface_at(coordinate: Vector2i) -> Vector2:
	return _surface_conditions.get(coordinate, Vector2.ZERO)

func _draw_weather_sprite(texture: Texture2D, destination: Rect2, source: Rect2, tint := Color.WHITE) -> void:
	var conditions := _surface_at(_surface_coordinate) if not cave_view and not underwater_view else Vector2.ZERO
	_canvas().draw_texture_rect_region(texture,destination,source,tint.darkened(conditions.y*.13))
	var group := "structures" if texture == _buildables_atlas else "resources" if texture == _resource_atlas else ""
	if conditions.x > .01 and not group.is_empty():
		if not _snow_masks.has(group):
			_snow_masks[group] = load("res://assets/world/cohesive/"+group+"_snow.png")
		_canvas().draw_texture_rect_region(_snow_masks[group],destination,source,Color(1,1,1,conditions.x))
var _entities: Array = []
var _active_mining: Dictionary = {}
var _simulation_running := true
var underwater_view := false
var cave_view := false
var _cave_texture: Texture2D
var _ridge_texture: Texture2D = preload("res://assets/world/ridge-v1.png")
var _mountain_profiles: Dictionary = {}
var _water_profiles: Dictionary = {}
var _wave_batches: Array[Array] = []
var _speech_cues: Dictionary = {}
var _cargo_cues: Dictionary = {}
var _door_cues: Dictionary = {}
var _indoor_states: Dictionary = {}
var _sun_offset := 5.0
var _night_light := false
var _occupied_homes: Dictionary = {}
var _crowd_offsets: Dictionary = {}
var _crowd_targets: Dictionary = {}
var _entity_stopping: Dictionary = {}
var _action_clocks: Dictionary = {}
var _speech_style: StyleBoxFlat
const CohesiveArt = preload("res://scripts/world/CohesiveArt.gd")
var _resource_atlas: Texture2D
const NaturalDetails = preload("res://scripts/world/NaturalDetails.gd")
const Elevation = preload("res://scripts/world/ElevationVisuals.gd")

func _cache_water_profiles() -> void:
	_water_profiles.clear()
	for coordinate: Vector2i in _tiles:
		var terrain := str(_tiles[coordinate].get("terrain", "")).to_lower()
		if terrain not in ["water", "ocean", "wetland", "swamp"]:
			continue
		var exposure := 0.0
		for offset: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
			if str(_tiles.get(coordinate + offset, {}).get("terrain", "")).to_lower() in ["water", "ocean"]:
				exposure += 0.25
		var flow := Vector2.ZERO
		var destination: Array = _tiles[coordinate].get("metadata", {}).get("flow_to", [])
		if destination.size() == 2:
			var target := Vector2i(int(destination[0]), int(destination[1]))
			if target != coordinate and str(_tiles.get(target, {}).get("terrain", "")).to_lower() in ["water", "ocean", "wetland", "swamp"]:
				var delta := Vector2(target - coordinate)
				flow = Vector2((delta.x - delta.y) * 32.0, (delta.x + delta.y) * 16.0).normalized()
		_water_profiles[coordinate] = {"exposure": exposure, "ocean": terrain == "ocean", "quiet": terrain in ["wetland", "swamp"], "edges": shoreline_edges(coordinate), "flow": flow}

func water_wave_strength(coordinate: Vector2i) -> float:
	var profile: Dictionary = _water_profiles.get(coordinate, {})
	if profile.is_empty():
		return 0.0
	var wind := clampf(_wind_speed / 20.0, 0, 1)
	var weather := clampf(_weather_intensity, 0, 1) * .2 if _weather == "RAIN" else 0.0
	var strength := (.12 + wind * .45 + weather) * lerpf(.35, 1.0, float(profile.exposure))
	if profile.ocean:
		strength += .25 * float(profile.exposure)
	if profile.quiet:
		strength *= .25
	return clampf(strength, .025, 1.0)

func _draw_water_waves(coordinate: Vector2i, center: Vector2) -> void:
	var profile: Dictionary = _water_profiles.get(coordinate, {})
	if profile.is_empty():
		return
	var strength := water_wave_strength(coordinate)
	var flow: Vector2 = profile.flow
	var direction := flow if not flow.is_zero_approx() else _wind_vector().normalized()
	if direction.is_zero_approx():
		direction = Vector2(1, .2).normalized()
	var speed := .42 if not flow.is_zero_approx() else .18 + strength * .35
	var seed := _seabed_random(coordinate, 83)
	# Local crests remain inside the tile diamond; no foam leaks onto land.
	var count := 1 if seed < .75 or not flow.is_zero_approx() else 0
	for crest in range(count):
		var phase := fposmod(_visual_seconds * speed + seed + crest * .5, 1)
		var fade := sin(phase * PI)
		var points := PackedVector2Array()
		for sample in range(5):
			var t := float(sample) / 4.0
			var across := Vector2(-direction.y, direction.x)
			var offset := across * ((t - .5) * 13.0) + direction * ((phase - .5) * 17.0 + sin(t * PI) * strength * 2.0)
			points.append(center + offset)
		var bucket := mini(2, int(fade * 3.0))
		if _wave_batches.size() == 3:
			for segment: int in range(points.size()-1):
				_wave_batches[bucket].append(points[segment])
				_wave_batches[bucket].append(points[segment+1])
	# Shore wash travels inward from cached bank edges, fading before its reset.
	if _wave_batches.size() == 3 and not profile.quiet:
		var diamond := _diamond_at(center)
		for edge: int in profile.edges:
			var phase := fposmod(_visual_seconds * .26 + seed, 1.0)
			var a := diamond[edge].lerp(center, .12 + phase * .22)
			var b := diamond[(edge + 1) % 4].lerp(center, .12 + phase * .22)
			var bucket := mini(2, int(sin(phase * PI) * 3.0))
			_wave_batches[bucket].append(a.lerp(b, .15))
			_wave_batches[bucket].append(a.lerp(b, .85))

func _flush_water_waves() -> void:
	# Six batched strokes replace two draw commands per individual crest.
	for bucket: int in range(_wave_batches.size()):
		if _wave_batches[bucket].is_empty():
			continue
		var alpha := (bucket+0.5)/3.0
		_canvas().draw_multiline(PackedVector2Array(_wave_batches[bucket]),Color(.35,.72,.87,alpha*.20),3.5,true)
		_canvas().draw_multiline(PackedVector2Array(_wave_batches[bucket]),Color(.77,.94,1,alpha*.35),1.1,true)


var deep_view := false

func update_mines(rows: Array) -> void:
	for row: Array in rows:
		var at := Vector2i(int(row[0]),int(row[1]))
		var mine: Dictionary = _tiles.get(at,{}).get("metadata",{}).get("cave",{}).get("deep",{})
		if mine.is_empty():
			continue
		var changed: bool = mine.get("surveyed",[]) != row[2]
		mine.surveyed = row[2]
		for ore: Array in row[3]:
			if mine.features.has(ore[0]) and mine.features[ore[0]].remaining != ore[1]:
				mine.features[ore[0]].remaining = ore[1]
				changed = true
		if changed and deep_view:
			queue_redraw()

func set_cave_view(enabled: bool, deep := false) -> void:
	deep_view = enabled and deep
	cave_view = enabled
	if enabled:
		underwater_view = false
	if _scenery_mesh != null:
		_scenery_mesh.visible = not (cave_view or underwater_view)
	if _terrain_mesh != null:
		_terrain_mesh.visible = not (enabled or underwater_view)
	if _dynamic_layer != null:
		_dynamic_layer.set_cave_view(enabled,deep_view)
	queue_redraw()

var _interior_ground: Dictionary = {}

func _ground_material(name: String) -> Texture2D:
	if not _interior_ground.has(name):
		var path := "res://assets/world/cohesive/" + name + ".png"
		if not ResourceLoader.exists(path):
			return null
		var material := CanvasTexture.new()
		material.diffuse_texture = load(path)
		material.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		material.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		_interior_ground[name] = material
	return _interior_ground[name]

func _interior_floor(coordinate: Vector2i, point: Vector2, name: String, colors: PackedColorArray) -> void:
	var uv := PackedVector2Array()
	for offset: Vector2 in [Vector2.ZERO,Vector2(1,0),Vector2(1,1),Vector2(0,1)]:
		uv.append((Vector2(coordinate)+offset)/4.0)
	_canvas().draw_polygon(_diamond_at(point), colors, uv, _ground_material(name))

func _water_corner_tint(corner: Vector2i) -> Color:
	var depth := 0.0
	var count := 0
	for offset: Vector2i in [Vector2i.ZERO,Vector2i(-1,0),Vector2i(0,-1),Vector2i(-1,-1)]:
		var cell: Dictionary = _tiles.get(corner+offset,{})
		if str(cell.get("terrain","")).to_lower() in ["water","ocean"]:
			depth += float(cell.get("metadata",{}).get("marine",{}).get("depth",5))
			count += 1
	var blend := clampf((depth/maxi(count,1)-2)/12.0,0,1)
	return Color("699f9b").lerp(Color("1d4a69"),blend)

func _interior_prop(key: String, base: Vector2, height: float, tint := Color.WHITE) -> void:
	var region: Rect2 = CohesiveArt.region("interiors", key)
	var texture: Texture2D = CohesiveArt.texture("interiors")
	if texture == null or region.size.y <= 0:
		return
	var size := region.size * (height / region.size.y)
	_canvas().draw_texture_rect_region(texture, Rect2(base - Vector2(size.x * .5, size.y), size), region, tint)

func _draw_caves() -> void:
	if not _is_dynamic_layer:
		_canvas().draw_rect(Rect2(-1000000, -1000000, 2000000, 2000000), Color("17171c"))
		for coordinate: Vector2i in _ordered_coordinates:
			var cave: Dictionary = _tiles[coordinate].get("metadata", {}).get("cave", {})
			if deep_view:
				cave = cave.get("deep",{})
			if cave.is_empty():
				continue
			var props: Array = []
			var floor_lookup := {}
			for at: Array in cave.get("floor", []):
				floor_lookup[Vector2i(int(at[0]), int(at[1]))] = true
			var surveyed := {}
			for seen: Array in cave.get("surveyed", cave.get("floor", [])):
				surveyed[Vector2i(int(seen[0]), int(seen[1]))] = true
			for cell: Array in cave.get("floor", []):
				var local_cell := Vector2i(int(cell[0]), int(cell[1]))
				# The observer sees the chamber shape; citizen discoveries stay private
				# until surveyed. A new cave must not appear as one isolated exit tile.
				var explored := surveyed.has(local_cell)
				var visibility := (.82 if explored else .46) if deep_view else (1.0 if explored else .58)
				var tile := coordinate + Vector2i(int(cell[0]), int(cell[1]))
				var point := map_to_local(tile)
				if not _is_on_screen(point, 150):
					continue
				var shade := _seabed_random(tile)
				_interior_floor(tile,point,"cave-floor",PackedColorArray([Color("a39c91") * Color(visibility,visibility,visibility,1)]))
				# Fine stone seams and grit preserve a readable, open walking surface.
				for speck in range(7):
					var offset := Vector2((_seabed_random(tile, speck + 30) - .5) * 38, (_seabed_random(tile, speck + 60) - .5) * 16)
					_canvas().draw_line(point + offset, point + offset + Vector2(3, 1), Color(.7, .68, .63, .13), 1)
				for delta: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1)]:
					if not floor_lookup.has(local_cell + delta):
						var a := point + Vector2(-tile_width * .5, 0) if delta.x == -1 else point + Vector2(0, -tile_height * .5)
						var b := point + Vector2(0, -tile_height * .5) if delta.x == -1 else point + Vector2(tile_width * .5, 0)
						var rise := Vector2(0, 27 + shade * 9)
						_canvas().draw_colored_polygon(PackedVector2Array([a, b, b-rise, a-rise]), Color("34343d") if delta.x == -1 else Color("40404a"))
						_canvas().draw_line(a-rise, b-rise, Color("696671"), 3)
						_canvas().draw_line(a-rise*.45, b-rise*.45, Color("292a32"), 2)
						props.append(["wall", point + Vector2(0, -5), 55, Color("a3a0a6") * Color(visibility,visibility,visibility,1)])
				if not explored:
					continue
				if _seabed_random(tile, 21) < 0.055 and local_cell.length() > 2:
					var decoration := 2 if shade < .6 else 3
					for glow in range(4, 0, -1):
						_canvas().draw_circle(point, glow * 7, Color(.12, .55, .65, .018))
					props.append(["crystal" if decoration == 2 else "stalagmite", point, 35])
				var feature: Dictionary = cave.get("features", {}).get("%d,%d" % [local_cell.x, local_cell.y], {})
				var feature_kind := str(feature.get("kind", ""))
				if feature_kind == "ore" and float(feature.get("remaining", 0)) > 0:
					if feature.has("vein"):
						for offset: Vector2i in [Vector2i.RIGHT,Vector2i.DOWN]:
							var next_cell := local_cell + offset
							var other: Dictionary = cave.features.get("%d,%d" % [next_cell.x,next_cell.y],{})
							if surveyed.has(next_cell) and other.get("vein","") == feature.vein and float(other.get("remaining",0)) > 0:
								_canvas().draw_line(point,point+map_to_local(offset),Color("c79b61"),2.5)
					props.append(["vein", point, 32])
				elif feature_kind in ["pool", "inscription"]:
					props.append([feature_kind, point, 28 if feature_kind == "pool" else 38])
				elif feature_kind == "unstable":
					props.append(["stalagmite", point, 24, Color("b59e85")])
			props.sort_custom(func(a: Array, b: Array) -> bool: return a[1].y < b[1].y)
			for prop: Array in props:
				_interior_prop(prop[0],prop[1],prop[2],prop[3] if prop.size()>3 else Color.WHITE)
			var entry := map_to_local(coordinate)
			_canvas().draw_arc(entry, 16, 0, TAU, 24, Color("b7b694"), 2)
			_canvas().draw_string(ThemeDB.fallback_font, entry + Vector2(-26, 27), "EXIT ↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("d6d2b7"))
			if surveyed.size() < floor_lookup.size():
				_canvas().draw_string(ThemeDB.fallback_font, entry + Vector2(-63, 43), "Unexplored passages", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("aca798"))
	else:
		for entity: Dictionary in _ordered_entities:
			var meta: Dictionary = entity.get("metadata", {})
			if not meta.get("in_cave", false) and not meta.get("cave_animal", false):
				continue
			if (int(meta.get("cave_depth",1)) == 2) != deep_view:
				continue
			var cell: Array = meta.get("cave_position", [0, 0])
			var target := Vector2(float(entity.x) + float(cell[0]), float(entity.y) + float(cell[1]))
			var point := _map_vector_to_local(_entity_visual_positions.get(str(entity.get("id", "")), target))
			if not _is_on_screen(point, 100):
				continue
			if meta.get("cave_animal", false):
				var cave: Dictionary = _tiles.get(Vector2i(int(entity.x),int(entity.y)),{}).get("metadata",{}).get("cave",{})
				if cave.has("surveyed") and cell not in cave.surveyed:
					continue
				_water_asset(_marine_life_texture, 0 if meta.get("state") == "rest" else int(_visual_seconds * 8) % 4, 4 if meta.get("species") == "bat" else 5, 4, 6, point + Vector2(0, -12), Vector2(48, 48) if meta.get("species") == "bat" else Vector2(25,25))
			else:
				if meta.get("cave_prepared", false):
					for ring: int in range(3,0,-1):
						_canvas().draw_circle(point + Vector2(0,-12), ring*17, Color(1,.75,.36,.025))
				_draw_agent(point, entity)
var _marine_texture: Texture2D
var _swim_texture: Texture2D
var _marine_life_texture: Texture2D
var _diving_actions_texture: Texture2D

func set_underwater_view(enabled: bool) -> void:
	cave_view = false
	underwater_view = enabled
	if _scenery_mesh != null:
		_scenery_mesh.visible = not (cave_view or underwater_view)
	if _terrain_mesh != null:
		_terrain_mesh.visible = not enabled
	if _dynamic_layer != null:
		_dynamic_layer.set_underwater_view(enabled)
	queue_redraw()

func _water_asset(texture: Texture2D, column: int, row: int, columns: int, rows: int, center: Vector2, size: Vector2, tint := Color.WHITE) -> void:
	if texture == null:
		return
	var cell := Vector2(texture.get_size()) / Vector2(columns, rows)
	var source := Rect2(Vector2(column, row) * cell, cell)
	if texture == _marine_texture:
		var starts := [0.0, 270.0, 576.0, 838.0]
		var heights := [270.0, 300.0, 252.0, 186.0]
		source.position.y = starts[row]
		source.size.y = heights[row]
	_canvas().draw_texture_rect_region(texture, Rect2(center - size * 0.5, size), source, tint)

func _seabed_random(coordinate: Vector2i, salt: int = 0) -> float:
	# Integer mixing avoids the diagonal stripes of linear modulo placement.
	var value := (coordinate.x * 374761393 + coordinate.y * 668265263 + salt * 144269) & 0x7fffffff
	value = ((value ^ (value >> 13)) * 1274126177) & 0x7fffffff
	return float(value ^ (value >> 16)) / 2147483647.0

func _draw_underwater() -> void:
	if not _is_dynamic_layer:
		_canvas().draw_rect(Rect2(-1000000, -1000000, 2000000, 2000000), Color("06172e"))
	for coordinate: Vector2i in _ordered_coordinates:
		var point := map_to_local(coordinate)
		if not _is_on_screen(point, 120):
			continue
		var wet := str(_tiles[coordinate].get("terrain", "")).to_lower() in ["water", "ocean"]
		var habitat: Dictionary = _tiles[coordinate].get("metadata", {}).get("marine", {})
		if not _is_dynamic_layer:
			if wet:
				var colors := PackedColorArray()
				for offset: Vector2i in [Vector2i.ZERO,Vector2i(1,0),Vector2i(1,1),Vector2i(0,1)]:
					colors.append(_water_corner_tint(coordinate+offset))
				_interior_floor(coordinate,point,"seabed-floor",colors)
			else:
				_canvas().draw_colored_polygon(_diamond_at(point),Color("10263e"))

		elif wet:
			var roll := _seabed_random(coordinate)
			var patch := sin(coordinate.x * 0.41) * cos(coordinate.y * 0.33)
			var jitter := Vector2((_seabed_random(coordinate, 1) - 0.5) * 20, (_seabed_random(coordinate, 2) - 0.5) * 9)
			if (str(habitat.get("habitat", "")) == "kelp" or (habitat.is_empty() and patch > 0.12)) and roll < 0.46:
				var height := lerpf(60, 105, _seabed_random(coordinate, 5))
				_interior_prop("kelp", point + jitter + Vector2(sin(_visual_seconds + roll*12)*1.5, 0), height * .7, Color("7aaeb0"))
			elif roll > 0.9:
				var prop := 1 if roll < 0.97 else 0
				_interior_prop("seagrass" if prop == 1 else "coral", point+jitter, 28, Color("87b8bc"))
			if str(habitat.get("landmark", "")) in ["wreck", "cave", "ruin"]:
				_interior_prop("wreck" if habitat.landmark == "wreck" else "columns" if habitat.landmark == "ruin" else "sea_arch", point, 65, Color("80bbc7"))
			elif str(habitat.get("habitat", "")) == "reef" and roll < 0.3:
				_interior_prop("coral", point, 36, Color("a49fc6"))
			if str(habitat.get("item", "")) == "pearl" and float(habitat.get("remaining", 0)) > 0:
				_interior_prop("shellfish", point, 16, Color("a9c9d8"))
			if roll < 0.025:
				var ray := PackedVector2Array([point + Vector2(-30, -210), point + Vector2(-10, -210), point + Vector2(70, 10), point + Vector2(10, 10)])
				_canvas().draw_colored_polygon(ray, Color(0.5, 0.85, 1, 0.025 + 0.01 * sin(_visual_seconds + roll * 50)))
			if roll < 0.08:
				var shimmer := 0.05 + 0.035 * sin(_visual_seconds * 0.8 + roll * 80)
				_canvas().draw_arc(point + jitter, 20, 0.3, 2.1, 12, Color(0.3, 0.7, 0.85, shimmer), 1)
			if roll < 0.18 and _quality_detail_cap > 0:
				var drift := fposmod(_visual_seconds * 0.12 + roll * 7, 1)
				_canvas().draw_circle(point + Vector2(sin(drift * TAU) * 18, -drift * 60), 0.8, Color(0.6, 0.85, 1, sin(drift * PI) * 0.3))
	for entity: Dictionary in _ordered_entities:
		if not _is_dynamic_layer or not bool(entity.get("underwater", false)):
			continue
		if not str(entity.get("carried_by", "")).is_empty():
			continue
		var key := str(entity.get("id", ""))
		var visual: Vector2 = _entity_visual_positions.get(key, Vector2(float(entity["x"]), float(entity["y"])))
		var center := _map_vector_to_local(visual)
		if not str(entity.get("carrying_casualty", "")).is_empty():
			_draw_rescue_pair(center, entity, true)
			continue
		if not _is_on_screen(center, 100):
			continue
		var metadata: Dictionary = entity.get("metadata", {})
		if bool(metadata.get("marine", false)):
			var species := str(metadata.get("species", "reef_fish"))
			var marine_row: int = {"reef_fish": 0, "crab": 1, "jellyfish": 2, "shark": 3}.get(species, 0)
			var frame := int(_visual_seconds * 6) % 4
			if species == "crab" and float(_entity_motion_amounts.get(key, 0)) < 0.01:
				frame = 0
			_canvas().draw_set_transform(center + Vector2(0, -5 if species == "crab" else -25), 0, Vector2(float(_entity_facing.get(key, 1)), 1))
			if species == "turtle":
				for side in [-1,1]:
					_canvas().draw_line(Vector2(3,side*3),Vector2(sin(_visual_seconds*4)*5,side*11),Color("76aa86"),4)
				_canvas().draw_circle(Vector2(9,0),3.2,Color("95bc86"))
				_canvas().draw_set_transform(center+Vector2(0,-25),0,Vector2(1,.78))
				_canvas().draw_circle(Vector2.ZERO,8,Color("386953"))
				_canvas().draw_arc(Vector2.ZERO,6,0,TAU,6,Color("bdd286"),1.5)
				_canvas().draw_set_transform(Vector2.ZERO)
				continue
			_water_asset(_marine_life_texture, frame, marine_row, 4, 6, Vector2.ZERO, Vector2(85, 65) if species == "shark" else Vector2(38, 38), Color("b0e1ec"))
			_canvas().draw_set_transform(Vector2.ZERO)
			continue
		var row: int = CITIZEN_AQUATIC_ROWS.get(str(entity.get("avatar_id", "scout")), 0)
		var phase := str(entity.get("dive_phase", "explore"))
		_canvas().draw_set_transform(center, 0, Vector2(float(_entity_facing.get(key, 1)), 1))
		if CitizenVisuals.has_native_action(str(entity.get("avatar_id", "scout")), "swim"):
			_draw_agent_sprite(Vector2.ZERO, "swim", _visual_seconds, str(entity.get("visual_avatar", entity.avatar_id)))
		elif _diving_actions_texture != null and phase in ["descend", "gather", "surface"]:
			var offset: int = {"descend": 0, "gather": 2, "surface": 4}[phase]
			_water_asset(_diving_actions_texture, offset + int(_visual_seconds * 4) % 2, row, 6, 8, Vector2.ZERO, Vector2(100, 100), Color("b0e1ec"))
		else:
			_water_asset(_swim_texture, int(_visual_seconds * 8) % 6, row, 6, 8, Vector2.ZERO, Vector2(100, 100), Color("b0e1ec"))
		_canvas().draw_set_transform(Vector2.ZERO)
		_canvas().draw_string(ThemeDB.fallback_font, center + Vector2(-20, -35), "O2 %d%%" % int(entity.get("oxygen", 100)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("9de5e8"))
		for bubble: int in range(3):
			var bubble_phase := fposmod(_visual_seconds * 0.5 + bubble * 0.3, 1)
			_canvas().draw_arc(center + Vector2(24 + sin(bubble_phase * 4) * 5, -bubble_phase * 45), 2, 0, TAU, 10, Color(0.6, 0.9, 1, 1 - bubble_phase))
var _visual_seconds := 0.0
var _bird_heights: Dictionary = {}

func set_simulation_running(running: bool) -> void:
	_simulation_running = running
	if not running:
		for key: Variant in _entity_target_positions:
			_entity_visual_positions[key] = _entity_target_positions[key]
			_entity_motion_amounts[key] = 0.0
	if _is_dynamic_layer:
		queue_redraw()
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.set_simulation_running(running)

func _visual_msec() -> int:
	return int(_visual_seconds * 1000.0)
var _hovered_tile := NO_TILE
var _selected_tile := NO_TILE
var _visible_chunk_center := Vector2i(0, 0)
var _active_layer := "terrain"
var _resource_positions: Dictionary = {}
var _population_positions: Dictionary = {}
var _entity_visual_positions: Dictionary = {}
var _entity_target_positions: Dictionary = {}
var _entity_motion_amounts: Dictionary = {}
var _entity_stride_distances: Dictionary = {}
var _entity_facing: Dictionary = {}
var _entity_back: Dictionary = {}
var _entity_turns: Dictionary = {}
var _entity_segment_starts: Dictionary = {}
var _entity_segment_elapsed: Dictionary = {}
var _movement_interval := 1.0
var _sprite_atlas: Texture2D
var _citizen_roster: Texture2D
var _buildables_atlas: Texture2D
var _agent_sprite_regions: Dictionary = {}
var _environment_atlas: Texture2D
var _resource_sprite_regions: Dictionary = {}
var _terrain_sprite_regions: Dictionary = {}
var _expansion_atlas: Texture2D
var _expansion_terrain_regions: Dictionary = {}
var _expansion_resource_regions: Dictionary = {}
var _animal_sprite_regions: Dictionary = {}
var _wildlife_atlas: Texture2D
var _wildlife_atlas_2: Texture2D
var _resource_fall_started_ms: Dictionary = {}
var _active_chops: Dictionary = {}
var _paint_target: Node2D
var _depth_items: Dictionary = {}
var _highlight_item: Node2D
var _ordered_coordinates: Array[Vector2i] = []
var _effect_coordinates: Array[Vector2i] = []
var _cap_color_cache: Dictionary = {}
var _ordered_resources: Array = []
var _ordered_structures: Array = []
var _ordered_entities: Array = []
var _local_view_rect := Rect2()
var _tile_view_rect := Rect2()
var _object_view_rect := Rect2()
var _draw_detail_level := 2
var _frame_average := .033
var _under_pressure := false
var _no_effects: Array[Vector2i] = []
var _quality_detail_cap := 2
var _has_action_animation := false
var _weather := "CLEAR"
var _weather_intensity := 0.0
var _wind_speed := 0.0
var _wind_direction := 0.0
var _temperature_c := 18.0
var _season := "SUMMER"
var _season_progress := 0.0
var _is_dynamic_layer := false
var _dynamic_layer: WorldRenderer
var _static_depth_objects: Array[Dictionary] = []
var _terrain_positions := {}
var _elevated_scenery := {}
var _scenery_mesh: MeshInstance2D
var _scenery_signature := 0
var _structure_scenery_signature := 0
var _terrain_mesh: MeshInstance2D
var _terrain_mesh_dirty := true


func _ready() -> void:
	self_modulate = preload("res://scripts/world/RealmStyle.gd").WORLD_TINT
	_load_sprite_atlas_config()
	set_process(_is_dynamic_layer)
	if not _is_dynamic_layer:
		_dynamic_layer = WorldRenderer.new()
		_dynamic_layer._is_dynamic_layer = true
		_dynamic_layer._quality_detail_cap = _quality_detail_cap
		_dynamic_layer.tile_width = tile_width
		_dynamic_layer.tile_height = tile_height
		_dynamic_layer.slab_depth = slab_depth
		_dynamic_layer.chunk_size = chunk_size
		_dynamic_layer.visible_chunk_radius = visible_chunk_radius
		_dynamic_layer.z_index = 1
		add_child(_dynamic_layer)


func _update_season_shader() -> void:
	if _terrain_mesh != null:
		var tints := {"SPRING":Vector3(.96,1.05,.97),"SUMMER":Vector3(1.04,1.01,.94),"AUTUMN":Vector3(1.13,.93,.78),"WINTER":Vector3(.89,.98,1.1)}
		_terrain_mesh.material.set_shader_parameter("season_tint",tints.get(_season,Vector3.ONE))

func configure_environment(calendar: Dictionary) -> void:
	var old_season := _season
	var old_progress := _season_progress
	_season = str(calendar.get("season","SUMMER")).to_upper()
	_season_progress = fposmod(float(calendar.get("day",1))-1.0,30.0)/30.0
	if old_season != _season or old_progress != _season_progress:
		_update_season_shader()
		for node: Node2D in _depth_items.values():
			node.queue_redraw()
	_sun_offset = clampf((float(calendar.get("hour",12))-12)*2,-14,14)
	_night_light = str(calendar.get("phase", "DAY")) in ["NIGHT", "DUSK"]
	_weather = str(calendar.get("weather", "CLEAR")).to_upper()
	_weather_intensity = clampf(float(calendar.get("weather_intensity", 0.0)), 0.0, 1.0)
	_wind_speed = maxf(float(calendar.get("wind_speed", 0.0)), 0.0)
	_wind_direction = float(calendar.get("wind_direction", 0.0))
	_temperature_c = float(calendar.get("feels_like_c", calendar.get("temperature_c", 18.0)))
	if _is_dynamic_layer:
		queue_redraw()
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.configure_environment(calendar)


func set_simulation_tick_rate(ticks_per_second: float) -> void:
	# Snapshots arrive once per simulation tick. Interpolate across that exact
	# interval so slow rates remain fluid and fast rates do not lag behind.
	_movement_interval = clampf(1.0 / maxf(ticks_per_second, 0.05), 0.08, 2.0)
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.set_simulation_tick_rate(ticks_per_second)


func set_visual_quality(quality: String) -> void:
	_quality_detail_cap = {"performance": 0, "balanced": 1, "high": 2}.get(quality.to_lower(), 2)
	for node in _depth_items.values():
		node.queue_redraw()
	_rebuild_scenery()
	queue_redraw()
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.set_visual_quality(quality)


func _wind_vector() -> Vector2:
	var radians := deg_to_rad(_wind_direction)
	return Vector2(sin(radians), cos(radians) * 0.35).normalized()


func _gust(seed_position: Vector2, flexibility: float = 1.0) -> float:
	if _wind_speed <= 0.05:
		return 0.0
	var phase := _visual_seconds * (1.1 + _wind_speed * 0.055) + seed_position.x * 0.021 + seed_position.y * 0.037
	var pulse := sin(phase) * 0.62 + sin(phase * 2.37 + 1.8) * 0.25 + sin(phase * 0.43) * 0.13
	return pulse * clampf(_wind_speed / 12.0, 0.0, 1.5) * flexibility


func _wind_angle(seed_position: Vector2, flexibility: float = 1.0) -> float:
	var direction_sign := signf(_wind_vector().x)
	if is_zero_approx(direction_sign):
		direction_sign = 1.0
	return _gust(seed_position, flexibility) * 0.022 * direction_sign if _quality_detail_cap > 0 else 0.0


func render_world(
	tiles: Dictionary,
	resources: Array = [],
	structures: Array = [],
	entities: Array = []
) -> void:
	_tiles = tiles if _is_dynamic_layer else tiles.duplicate(true)
	_flood_coordinates.clear()
	for coordinate: Vector2i in _tiles:
		if bool(_tiles[coordinate].get("metadata", {}).get("flooded", false)):
			_flood_coordinates.append(coordinate)
	_cache_water_profiles()
	_terrain_mesh_dirty = true
	_resources = resources if _is_dynamic_layer else resources.duplicate(true)
	_structures = structures if _is_dynamic_layer else structures.duplicate(true)
	_cache_road_cells()
	update_entities(entities)
	_refresh_resource_positions()
	_rebuild_draw_order()
	queue_redraw()
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer._mountain_profiles = _mountain_profiles
		_dynamic_layer.render_world(_tiles, _resources, _structures, _entities)
		var surface_rows := []
		for at: Vector2i in _tiles:
			var metadata: Dictionary = _tiles[at].get("metadata",{})
			if metadata.get("snow_cover",0) > .01 or metadata.get("surface_wetness",0) > .01:
				surface_rows.append([at.x,at.y,metadata.get("snow_cover",0),metadata.get("surface_wetness",0)])
		update_surface_conditions(surface_rows)


## Returns the inclusive map-space bounds of the currently loaded tiles.
## WorldRenderer is a Node2D rather than a TileMapLayer, so callers must use
## this explicit compatibility helper instead of relying on TileMap APIs.
func get_used_rect() -> Rect2i:
	if _tiles.is_empty():
		return Rect2i()
	var first: Vector2i = _tiles.keys()[0]
	var minimum := first
	var maximum := first
	for coordinate: Vector2i in _tiles:
		minimum.x = mini(minimum.x, coordinate.x)
		minimum.y = mini(minimum.y, coordinate.y)
		maximum.x = maxi(maximum.x, coordinate.x)
		maximum.y = maxi(maximum.y, coordinate.y)
	return Rect2i(minimum, maximum - minimum + Vector2i.ONE)


func update_floods(tiles: Array) -> void:
	for coordinate: Vector2i in _flood_coordinates:
		if _tiles.has(coordinate):
			_tiles[coordinate].get("metadata", {}).erase("flooded")
	_flood_coordinates.clear()
	for tile: Dictionary in tiles:
		var coordinate := Vector2i(int(tile.x), int(tile.y))
		_flood_coordinates.append(coordinate)
		if _tiles.has(coordinate):
			_tiles[coordinate].get("metadata", {})["flooded"] = true
	queue_redraw()


func update_structures(structures: Array) -> void:
	_structures = structures if _is_dynamic_layer else structures.duplicate(true)
	_cache_road_cells()
	_rebuild_draw_order()
	var signature := hash(_structures)
	if signature != _structure_scenery_signature:
		_structure_scenery_signature = signature
		_rebuild_scenery()
	if _is_dynamic_layer:
		queue_redraw()
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.update_structures(_structures)


func update_resources(resources: Array) -> void:
	_resources = resources if _is_dynamic_layer else resources.duplicate(true)
	var falling_now: Dictionary = {}
	for resource: Dictionary in _resources:
		if str(resource.get("visual_state", "standing")) == "fallen":
			falling_now[str(resource.get("id", ""))] = true
	for key: Variant in _resource_fall_started_ms.keys():
		if not falling_now.has(str(key)):
			_resource_fall_started_ms.erase(key)
	_refresh_resource_positions()
	_rebuild_draw_order()
	var signature := hash(_resources.map(func(r: Dictionary) -> Array: return [r.get("x"), r.get("y"), r.get("type"), r.get("visual_state")]))
	if signature != _scenery_signature:
		_scenery_signature = signature
		_rebuild_scenery()
	if _is_dynamic_layer or _active_layer == "resources":
		queue_redraw()
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.update_resources(_resources)


func update_entities(entities: Array) -> void:
	_entities = entities if _is_dynamic_layer else entities.duplicate(true)
	_population_positions.clear()
	_active_chops.clear()
	_active_mining.clear()
	_has_action_animation = false
	var present: Dictionary = {}
	for entity: Dictionary in _entities:
		if str(entity.get("action", "")).to_lower() in ["fish", "cook", "shared_meal"]:
			_has_action_animation = true
		if str(entity.get("action", "idle")).to_lower() in ["move", "wander", "patrol", "regroup", "return_home", "seek_water", "seek_shelter", "seek_weather_shelter", "forage", "flee", "chase", "hunt", "feed", "graze", "drink", "root", "chop", "gather", "pluck", "build", "craft", "sleep", "migrate", "follow_parent", "care_young", "nest"]:
			_has_action_animation = true
		var key := str(entity.get("id", "%s,%s" % [entity.get("x", 0), entity.get("y", 0)]))
		var cargo: Dictionary = entity.get("cargo_transfer", {})
		if not cargo.is_empty() and _cargo_cues.get(key, {}).get("id", "") != cargo.get("id", ""):
			_cargo_cues[key] = {"id":cargo.id,"started":_visual_seconds if _indoor_states.has(key) else -100.0,"data":cargo}
		var inside := bool(entity.get("indoors", false))
		var residence: Variant = entity.get("sleep_home_position")
		if _indoor_states.has(key) and bool(_indoor_states[key].inside) != inside:
			var home: Variant = residence if residence is Array else _indoor_states[key].home
			if home is Array and home.size() == 2:
				_door_cues[Vector2i(int(home[0]),int(home[1]))] = _visual_seconds
		_indoor_states[key] = {"inside":inside,"home":residence}
		var action_name := str(entity.get("action", "idle")).to_lower()
		if _action_clocks.get(key, {}).get("action", "") != action_name:
			_action_clocks[key] = {"action":action_name,"started":_visual_seconds}
		var target := Vector2(float(entity.get("x", 0)), float(entity.get("y", 0)))
		var speech: Dictionary = entity.get("metadata", {}).get("speech", {})
		if not speech.is_empty() and _speech_cues.get(key, {}).get("id", "") != speech.get("id", ""):
			_speech_cues[key] = {"id": speech.id, "started": _visual_seconds, "text": str(speech.get("text", "")).left(240)}
			var paragraph := TextParagraph.new()
			paragraph.width = 220
			paragraph.add_string(str(_speech_cues[key].text), ThemeDB.fallback_font, 13)
			_speech_cues[key]["paragraph"] = paragraph
		var cave_meta: Dictionary = entity.get("metadata", {})
		if cave_meta.get("in_cave", false) or cave_meta.get("cave_animal", false):
			var cave_at: Array = cave_meta.get("cave_position", [0, 0])
			target += Vector2(float(cave_at[0]), float(cave_at[1]))
		present[key] = true
		_entity_stopping[key] = str(entity.get("action", "idle")).to_lower() in ["idle", "sleep", "rest", "drink", "eat", "build", "craft", "fish", "cook"]
		var previous_target: Vector2 = _entity_target_positions.get(key, target)
		if not _entity_visual_positions.has(key) or not _simulation_running:
			_entity_visual_positions[key] = target
			_entity_segment_starts[key] = target
			_entity_segment_elapsed[key] = _movement_interval
		elif previous_target.distance_squared_to(target) > 0.00001:
			_entity_segment_starts[key] = _entity_visual_positions[key]
			_entity_segment_elapsed[key] = 0.0
		_entity_target_positions[key] = target
		var map_position := Vector2i(roundi(target.x), roundi(target.y))
		_population_positions[map_position] = int(_population_positions.get(map_position, 0)) + 1
		if str(entity.get("action", "")).to_lower() in ["chop", "gather", "mine"]:
			var action_target_value: Variant = entity.get("action_target", {})
			if action_target_value is Dictionary:
				var resource_id := str((action_target_value as Dictionary).get("resource_id", ""))
				var progress := clampf(float(entity.get("action_progress", 0.0)), 0.0, 1.0)
				var rx := int(action_target_value.get("resource_x", -99999))
				var ry := int(action_target_value.get("resource_y", -99999))
				if not resource_id.is_empty() and progress > 0.0 and absf(target.x - rx) + absf(target.y - ry) == 1.0:
					if str(entity.get("action", "")) == "chop":
						_active_chops[resource_id] = progress
					elif str(action_target_value.get("resource_type", "")) in ["stone", "ore"]:
						_active_mining[resource_id] = progress
	for key: Variant in _entity_visual_positions.keys():
		if not present.has(key):
			_entity_visual_positions.erase(key)
			_entity_target_positions.erase(key)
			_entity_segment_starts.erase(key)
			_entity_segment_elapsed.erase(key)
			_entity_motion_amounts.erase(key)
			_entity_stride_distances.erase(key)
			_entity_facing.erase(key)
			_entity_back.erase(key)
			_entity_turns.erase(key)
			_crowd_offsets.erase(key)
			_entity_stopping.erase(key)
			_action_clocks.erase(key)
	if _is_dynamic_layer:
		_ordered_entities = _entities.duplicate()
		_ordered_entities.sort_custom(_sort_resources)
		_occupied_homes.clear()
		for resident: Dictionary in _ordered_entities:
			var home: Variant = resident.get("sleep_home_position")
			if bool(resident.get("indoors",false)) and home is Array and home.size() == 2:
				_occupied_homes[Vector2i(int(home[0]),int(home[1]))] = true
		_crowd_targets.clear()
		var groups := {}
		for entity: Dictionary in _ordered_entities:
			if str(entity.get("kind", "agent")).to_lower() != "agent" or bool(entity.get("indoors", false)) or entity.get("carried_by") != null or entity.get("infant_carried_by") != null:
				continue
			var cell := Vector2i(int(entity.get("x",0)),int(entity.get("y",0)))
			if not groups.has(cell):
				groups[cell] = []
			groups[cell].append(str(entity.get("id", "")))
		for cell: Vector2i in groups:
			var ids: Array = groups[cell]
			ids.sort()
			if ids.size() < 2:
				continue
			for i: int in range(ids.size()):
				_crowd_targets[ids[i]] = Vector2.from_angle(i * TAU / ids.size()) * Vector2(7,3)

	else:
		_ordered_entities.clear()
	if _is_dynamic_layer or _active_layer == "population":
		queue_redraw()
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.update_entities(_entities)


func _process(delta: float) -> void:
	if not _simulation_running:
		return
	_visual_seconds += delta
	if OS.has_feature("web"):
		_frame_average = lerpf(_frame_average,minf(.1,delta),.06)
		if _frame_average > .039:
			_under_pressure = true
		elif _frame_average < .035:
			_under_pressure = false
	# Advance once per rendered frame: 30 FPS on web, 60 on desktop.
	# Never add a second animation timer that would introduce uneven cadence.
	var changed := false
	var living_birds := {}
	for animal: Dictionary in _entities:
		if animal.get("metadata", {}).get("species", "") != "songbird":
			continue
		var key := str(animal.get("id", ""))
		living_birds[key] = true
		var destination := float(animal.get("metadata", {}).get("altitude", 0))
		var current := float(_bird_heights.get(key, destination))
		_bird_heights[key] = destination if preload("res://scripts/ui/AtlasTheme.gd").reduced_motion else move_toward(current, destination, delta * 24)
		changed = true
	for key: String in _bird_heights.keys():
		if not living_birds.has(key):
			_bird_heights.erase(key)
	for key: Variant in _entity_visual_positions:
		var current: Vector2 = _entity_visual_positions[key]
		var target: Vector2 = _entity_target_positions.get(key, current)
		if not _local_view_rect.has_point(_map_vector_to_local(target)):
			_entity_visual_positions[key] = target
			_entity_segment_starts[key] = target
			_entity_segment_elapsed[key] = _movement_interval
			_entity_motion_amounts[key] = 0.0
			continue
		var start: Vector2 = _entity_segment_starts.get(key, current)
		var elapsed: float = minf(float(_entity_segment_elapsed.get(key, 0.0)) + delta, _movement_interval)
		_entity_segment_elapsed[key] = elapsed
		var progress := clampf(elapsed / maxf(_movement_interval, 0.001), 0.0, 1.0)
		# Ease the final segment only when the backend reports a stationary action.
		if bool(_entity_stopping.get(key, false)):
			progress = progress + progress*progress - progress*progress*progress
		# Continuous travel keeps constant speed across intermediate tile boundaries.
		var next := start.lerp(target, progress)
		_entity_motion_amounts[key] = next.distance_to(current) / maxf(delta, 0.001)
		if next.distance_squared_to(current) > 0.00001:
			_record_visual_motion(str(key), current, next)
			_entity_visual_positions[key] = next
			changed = true
	for key: Variant in _entity_visual_positions:
		var offset: Vector2 = _crowd_offsets.get(key, Vector2.ZERO)
		var target_offset: Vector2 = _crowd_targets.get(key, Vector2.ZERO)
		var eased := offset.move_toward(target_offset, delta * 18.0)
		_crowd_offsets[key] = eased
		changed = changed or not eased.is_equal_approx(offset)
	var has_falling_tree := _resource_fall_started_ms.values().any(func(started: Variant) -> bool:
		return _visual_msec() - int(started) < 900
	)
	var has_environment_motion := _planet_animated or _wind_speed > 0.15 or _weather != "CLEAR" or (not _water_profiles.is_empty() and not cave_view)
	var speaking := _speech_cues.values().any(func(cue: Dictionary) -> bool: return _visual_seconds - float(cue.started) < 5.0)
	var interacting := _cargo_cues.values().any(func(cue: Dictionary) -> bool: return _visual_seconds-float(cue.started) < 1.3) or _door_cues.values().any(func(started: float) -> bool: return _visual_seconds-started < 1.5)
	if changed or _has_action_animation or has_falling_tree or has_environment_motion or speaking or interacting:
		queue_redraw()


func _record_visual_motion(entity_id: String, previous: Vector2, next: Vector2) -> void:
	var displacement := _map_vector_to_local(next) - _map_vector_to_local(previous)
	if absf(displacement.y) > 0.10:
		var back := displacement.y < 0
		if _entity_back.has(entity_id) and bool(_entity_back[entity_id]) != back:
			_entity_turns[entity_id] = _visual_seconds
		_entity_back[entity_id] = back
	_entity_stride_distances[entity_id] = float(_entity_stride_distances.get(entity_id, 0.0)) + displacement.length()
	if absf(displacement.x) > 0.10:
		_entity_facing[entity_id] = -1.0 if displacement.x < 0.0 else 1.0


func set_observation_layer(layer_name: String) -> void:
	_active_layer = layer_name
	queue_redraw()
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.set_observation_layer(layer_name)


func get_entity_visual_local(entity_id: String) -> Vector2:
	if not _is_dynamic_layer and _dynamic_layer != null:
		return _dynamic_layer.get_entity_visual_local(entity_id)
	var map_position: Vector2 = _entity_visual_positions.get(entity_id, Vector2.ZERO)
	if not _entity_visual_positions.has(entity_id):
		for entity: Dictionary in _entities:
			if str(entity.get("id", "")) == entity_id:
				map_position = Vector2(float(entity.get("x", 0)), float(entity.get("y", 0)))
				break
	return _map_vector_to_local(map_position) + Vector2(_crowd_offsets.get(entity_id, Vector2.ZERO))


func get_entity_at(map_position: Vector2i) -> Dictionary:
	for entity: Dictionary in _entities:
		if Vector2i(int(entity["x"]), int(entity["y"])) == map_position:
			return entity
	return {}


func get_structure_at(map_position: Vector2i) -> Dictionary:
	for structure: Dictionary in _structures:
		if Vector2i(int(structure["x"]), int(structure["y"])) == map_position:
			return structure
	return {}


func get_resource_at(map_position: Vector2i) -> Dictionary:
	for resource: Dictionary in _resources:
		if Vector2i(resource["x"], resource["y"]) == map_position:
			return resource
	return {}


func map_to_local(map_position: Vector2i) -> Vector2:
	return Vector2(
		float(map_position.x - map_position.y) * tile_width * 0.5,
		float(map_position.x + map_position.y) * tile_height * 0.5 - _surface_height(Vector2(map_position))
	)


func local_to_map(local_position: Vector2) -> Vector2i:
	var map_x := local_position.x / tile_width + local_position.y / tile_height
	var map_y := local_position.y / tile_height - local_position.x / tile_width
	var found := Vector2i(roundi(map_x), roundi(map_y))
	var depth := -INF
	for height: int in range(5):
		var candidate := Vector2i(roundi(map_x+height*Elevation.STEP/tile_height),roundi(map_y+height*Elevation.STEP/tile_height))
		if _tiles.has(candidate) and Geometry2D.is_point_in_polygon(local_position,_diamond_at(map_to_local(candidate))) and candidate.x+candidate.y > depth:
			found = candidate
			depth = candidate.x+candidate.y
	return found

func _surface_height(at: Vector2) -> float:
	if cave_view or underwater_view:
		return 0.0
	var origin := Vector2i(floori(at.x),floori(at.y))
	var fraction := at-Vector2(origin)
	return lerpf(lerpf(Elevation.level(_tiles,origin),Elevation.level(_tiles,origin+Vector2i(1,0)),fraction.x),lerpf(Elevation.level(_tiles,origin+Vector2i(0,1)),Elevation.level(_tiles,origin+Vector2i(1,1)),fraction.x),fraction.y)*Elevation.STEP

func ground_to_local(at: Vector2i) -> Vector2:
	return map_to_local(at)+Vector2(0,(Elevation.level(_tiles,at)-Elevation.ground_level(_tiles,at))*Elevation.STEP if not cave_view and not underwater_view else 0)


func set_hovered_tile(map_position: Vector2i) -> void:
	if _hovered_tile == map_position:
		return
	_hovered_tile = map_position
	if _is_dynamic_layer:
		queue_redraw()
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.set_hovered_tile(map_position)


func set_selected_tile(map_position: Vector2i) -> void:
	_selected_tile = map_position
	_refresh_interiors()
	if _is_dynamic_layer:
		queue_redraw()
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.set_selected_tile(map_position)


func _refresh_interiors() -> void:
	for node in _depth_items.values():
		if node.item.get("kind", "") == "structure":
			node.queue_redraw()


func clear_selection() -> void:
	_selected_tile = NO_TILE
	_refresh_interiors()
	if _is_dynamic_layer:
		queue_redraw()
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.clear_selection()


func set_visible_chunk_center(chunk_position: Vector2i) -> void:
	if _visible_chunk_center == chunk_position:
		return
	_visible_chunk_center = chunk_position
	_terrain_mesh_dirty = true
	_rebuild_draw_order()
	queue_redraw()
	if not _is_dynamic_layer and _dynamic_layer != null:
		_dynamic_layer.set_visible_chunk_center(chunk_position)


func get_visible_chunk_count() -> int:
	var diameter := visible_chunk_radius * 2 + 1
	return diameter * diameter


func _draw() -> void:
	if _cave_texture == null:
		_cave_texture = load("res://assets/pixel_art/aquatic/mountains_caves_v1.png")
	if cave_view or underwater_view:
		for node in _depth_items.values():
			node.visible = false
		if _highlight_item != null:
			_highlight_item.visible = false
	elif _highlight_item != null:
		_highlight_item.visible = true
	if cave_view:
		_update_local_view_rect()
		_draw_caves()
		return
	if _tiles.is_empty():
		return
	_update_local_view_rect()
	if _marine_texture == null and ResourceLoader.exists("res://assets/pixel_art/aquatic/marine_atlas.png"):
		_marine_texture = load("res://assets/pixel_art/aquatic/marine_atlas.png")
	if _marine_life_texture == null and ResourceLoader.exists("res://assets/world/cohesive/interior-wildlife.png"):
		_marine_life_texture = load("res://assets/world/cohesive/interior-wildlife.png")
	if _diving_actions_texture == null and ResourceLoader.exists("res://assets/pixel_art/aquatic/diving_actions_v1.png"):
		_diving_actions_texture = load("res://assets/pixel_art/aquatic/diving_actions_v1.png")
	if _swim_texture == null and ResourceLoader.exists("res://assets/pixel_art/aquatic/swimming_atlas.png"):
		_swim_texture = load("res://assets/pixel_art/aquatic/swimming_atlas.png")
	if underwater_view:
		_draw_underwater()
		return

	_wave_batches = [[],[],[]]
	var effects := _no_effects if _draw_detail_level == 0 else _effect_coordinates
	for coordinate: Vector2i in (effects if _is_dynamic_layer else _ordered_coordinates):
		var tile_position: Vector2 = _terrain_positions.get(coordinate,Vector2.ZERO)
		if not _is_on_screen(tile_position, 400.0 if _mountain_profiles.has(coordinate) else 100.0):
			continue
		if _is_dynamic_layer:
			# Scatter ambient details across patches instead of issuing identical
			# animated grass/wave strokes on every single tile each frame.
			_draw_dynamic_tile_effects(coordinate, _tiles[coordinate], tile_position)
		else:
			_draw_tile(coordinate, _tiles[coordinate], tile_position)
			var ancient: Dictionary = _tiles[coordinate].get("metadata", {}).get("ancient_site", {})
			if not ancient.is_empty():
				_canvas().draw_set_transform(tile_position)
				if ancient.get("kind", "") in ["ruined_workshop", "unusual_plants", "mineral_formation"]:
					preload("res://scripts/world/InventionVisuals.gd").site(_canvas(),str(ancient.kind))
				else:
					preload("res://scripts/world/AntiquityVisuals.gd").paint(_canvas(), str(ancient.get("kind", "inscription")))
				_canvas().draw_set_transform(Vector2.ZERO)

	if not _is_dynamic_layer:
		return
	_flush_water_waves()
	_draw_planet()

	# Static scenery is sorted only when world data changes. Merge moving
	# citizens into that order instead of sorting every tree and cliff per frame.
	var moving: Array[Dictionary] = []
	for entity: Dictionary in _ordered_entities:
		var key := str(entity.get("id", "%s,%s" % [entity.x, entity.y]))
		var visual: Vector2 = _entity_visual_positions.get(key, Vector2(entity.x, entity.y))
		var base := _walking_position(key,visual) + Vector2(_crowd_offsets.get(key, Vector2.ZERO))
		if _is_on_screen(base,180.0):
			moving.append({"kind":"entity","data":entity,"base":base,"sort_y":(visual.x+visual.y)*tile_height*.5})
	moving.sort_custom(_sort_ground_objects)
	var objects: Array[Dictionary] = []
	var cursor := 0
	for item: Dictionary in _static_depth_objects:
		if not _is_on_screen(item.base,180.0) and item.kind != "mountain":
			continue
		while cursor < moving.size() and _sort_ground_objects(moving[cursor],item):
			objects.append(moving[cursor])
			cursor += 1
		objects.append(item)
	while cursor < moving.size():
		objects.append(moving[cursor])
		cursor += 1
	_sync_depth_items(objects)


func _paint_depth_item(object: Dictionary) -> void:
	match object.kind:
		"terrace":
			var at := Vector2i(int(object.data.x),int(object.data.y))
			if object.get("edge",false):
				Elevation.faces(self,at,object.base)
				Elevation.illustrated(self,at,object.base)
				_draw_terrain_sprite(object.base,str(_tiles[at].get("terrain","grass")).to_lower(),int(_tiles[at].get("metadata",{}).get("variant",0)),at)
			if _elevated_scenery.has(at):
				_canvas().draw_mesh(_elevated_scenery[at],null)
		"mountain": _draw_mountain(Vector2i(object.data.x,object.data.y),object.base,0.8)
		"resource": _draw_depth_resource(object.data)
		"structure": _draw_structure(object.base, object.data)
		"entity": _draw_depth_entity(object.data,object.base)
		"entrance": _interior_prop("entrance", object.base+Vector2(0,9),73)


func _canvas() -> Node2D:
	return _paint_target if _paint_target != null else self


func _sync_depth_items(objects: Array[Dictionary]) -> void:
	var seen := {}
	var rank := 0
	var ambient_budget := 48 if _draw_detail_level > 0 else 0
	for item: Dictionary in objects:
		var key: String
		if item.kind == "entity":
			key = "entity:"+str(item.data.get("id", ""))
		else:
			if not item.has("draw_key"):
				item.draw_key = str(item.kind)+":"+str(item.data.get("id", ""))+":"+str(item.data.get("x",0))+":"+str(item.data.get("y",0))
			key = item.draw_key
		seen[key] = true
		var node = _depth_items.get(key)
		if node == null:
			node = preload("res://scripts/world/RetainedDepthItem.gd").new()
			node.renderer = self
			node.self_modulate = self_modulate
			node.phase = float(posmod(hash(key),100))*.001
			add_child(node)
			_depth_items[key] = node
		var changed: bool = not is_same(node.item, item) and node.item != item
		node.item = item
		var was_visible: bool = node.visible
		node.visible = true
		if int(node.get_meta("draw_rank",-1)) != rank:
			RenderingServer.canvas_item_set_draw_index(node.get_canvas_item(),rank)
			node.set_meta("draw_rank",rank)
		rank += 1
		var animated: bool = false
		if item.kind == "resource":
			var resource_type := str(item.data.get("type",""))
			var falling := str(item.data.get("visual_state","")) == "fallen"
			animated = falling or (resource_type == "tree" and ambient_budget > 0)
			if animated and not falling:
				ambient_budget -= 1
		if item.kind == "structure":
			animated = str(item.data.get("structure_type", "")).to_lower() in ["campfire", "torch", "farm", "shelter", "house", "home", "tent", "storage", "workbench"]
		var waterfall: bool = item.kind == "terrace" and _water_profiles.has(Vector2i(item.data.x,item.data.y))
		var effect_due: bool = floori((_visual_seconds+node.phase)*10) != floori((node.last_paint+node.phase)*10)
		# Position, pose data and visibility changes always paint immediately.
		# Retain stationary sprites between animation frames on the web.
		var actor_due: bool = item.kind == "entity" and (_quality_detail_cap > 0 or _visual_seconds-node.last_paint >= .06)
		if changed or not was_visible or actor_due or ((waterfall or animated) and effect_due):
			node.queue_redraw()
	for key: String in _depth_items:
		if not seen.has(key):
			_depth_items[key].visible = false
	if _highlight_item == null:
		_highlight_item = preload("res://scripts/world/RetainedDepthItem.gd").new()
		_highlight_item.renderer = self
		_highlight_item.highlight = true
		add_child(_highlight_item)
	RenderingServer.canvas_item_set_draw_index(_highlight_item.get_canvas_item(),rank)
	_highlight_item.queue_redraw()


func _sort_ground_objects(a: Dictionary, b: Dictionary) -> bool:
	# The raised ground is a second terrain pass. Finish its faces and tops
	# before merging actors with trees, buildings and mountain silhouettes.
	var ground: bool = a.get("kind","") == "terrace"
	if ground != (b.get("kind","") == "terrace"):
		return ground
	var a_depth := float(a.get("sort_y",a.base.y))
	var b_depth := float(b.get("sort_y",b.base.y))
	if not is_equal_approx(a_depth, b_depth):
		return a_depth < b_depth
	if not is_equal_approx(a.base.x, b.base.x):
		return a.base.x < b.base.x
	return str(a.data.get("id", "")) < str(b.data.get("id", ""))


func _draw_depth_resource(resource: Dictionary) -> void:
	var resource_position := Vector2i(resource["x"], resource["y"])
	var resource_local := map_to_local(resource_position)
	if not _is_on_screen(resource_local, 150.0):
		return
	var resource_type := str(resource["type"]).to_lower()
	if _draw_detail_level == 0 and resource_type in ["plant", "mushroom", "reeds", "lily", "herb"]:
		return
	if _draw_resource_sprite(resource_local, resource):
		return
	match resource_type:
		"tree":
			var produce_capacity: float = float(resource.get("produce_capacity", 0.0))
			var produce_ratio: float = (
				float(resource.get("produce_quantity", 0.0)) / produce_capacity
				if produce_capacity > 0.0 else 0.0
			)
			_draw_tree(
				resource_local,
				float(resource.get("growth", 1.0)),
				int(resource.get("variant", 0)),
				produce_ratio
			)
		"stone":
			_draw_stone(resource_local, float(resource.get("capacity", 100.0)), int(resource.get("variant", 0)))
		"plant":
			_draw_plant(resource_local, float(resource.get("growth", 1.0)), int(resource.get("variant", 0)))
		"bush":
			_draw_bush(resource_local, float(resource.get("growth", 1.0)), int(resource.get("variant", 0)))
		"mushroom":
			_draw_mushrooms(resource_local, int(resource.get("variant", 0)))
		"log":
			_draw_log(resource_local)
		"stump":
			_draw_stump(resource_local)
		"reeds":
			_draw_reeds(resource_local)
		"lily":
			_draw_lily(resource_local, int(resource.get("variant", 0)))
		"carcass":
			_draw_carcass(resource_local, float(resource.get("quantity", 0)), str(resource.get("visual_state", "fresh")))

func _draw_depth_entity(entity: Dictionary, foot: Vector2) -> void:
	if bool(entity.get("metadata", {}).get("marine", false)) or entity.get("metadata", {}).get("in_cave", false) or entity.get("metadata", {}).get("cave_animal", false):
		return
	var entity_position := Vector2i(int(entity["x"]), int(entity["y"]))
	var entity_local := map_to_local(entity_position)
	if _is_coordinate_visible(entity_position) and _is_on_screen(entity_local, 150.0):
		var key := str(entity.get("id", "%s,%s" % [entity["x"], entity["y"]]))
		var visual: Vector2 = _entity_visual_positions.get(key, Vector2(entity_position))
		if bool(entity.get("metadata", {}).get("vessel", false)):
			var anchored := bool(entity.get("metadata", {}).get("anchored", true))
			_draw_buildable_sprite(_map_vector_to_local(visual) + Vector2(0, sin(_visual_seconds*1.5)* (0.4 if anchored else 1.2)), "boat")
		elif str(entity.get("kind", "agent")).to_lower() == "animal":
			_draw_animal(_map_vector_to_local(visual), entity)
		else:
			_draw_agent(foot, entity)


func _draw_tile(coordinate: Vector2i, tile_data: Dictionary, center: Vector2) -> void:
	var diamond := _diamond_at(center)
	var terrain := str(tile_data.get("terrain", "grass")).to_lower()
	var variant: int = int(tile_data.get("metadata", {}).get("variant", 0))
	var color: Color = _terrain_variant_color(TERRAIN_COLORS.get(terrain, FALLBACK_COLOR), variant)

	var used_atlas_tile := _terrain_mesh != null or _draw_terrain_sprite(center, terrain, variant, coordinate)
	if not used_atlas_tile and not _tiles.has(coordinate + Vector2i(1, 0)):
		_canvas().draw_colored_polygon(PackedVector2Array([
			diamond[1], diamond[2], diamond[2] + Vector2(0, slab_depth),
			diamond[1] + Vector2(0, slab_depth)
		]), RIGHT_EDGE_COLOR)
	if not used_atlas_tile and not _tiles.has(coordinate + Vector2i(0, 1)):
		_canvas().draw_colored_polygon(PackedVector2Array([
			diamond[2], diamond[3], diamond[3] + Vector2(0, slab_depth),
			diamond[2] + Vector2(0, slab_depth)
		]), LEFT_EDGE_COLOR)

	if not used_atlas_tile:
		_canvas().draw_colored_polygon(diamond, color)
	_draw_layer_overlay(coordinate, diamond, tile_data)
	var surface := _surface_at(coordinate)
	if surface.y > .65 and (coordinate.x*7+coordinate.y*13)%11 == 0:
		_canvas().draw_set_transform(center,0,Vector2(1,.42))
		_canvas().draw_circle(Vector2.ZERO,8*surface.y,Color(.39,.57,.63,.35))
		_canvas().draw_set_transform(Vector2.ZERO)
	if bool(tile_data.get("metadata", {}).get("flooded", false)):
		_canvas().draw_colored_polygon(diamond, Color(0.15, 0.47, 0.65, 0.65))
		_canvas().draw_line(center - Vector2(10, 0), center + Vector2(10, 0), Color("86c6d9"), 1.5)
	if _draw_detail_level > 1 and terrain not in ["grass", "forest", "water", "ocean", "wetland", "swamp", "ice", "savanna"] and (not used_atlas_tile or terrain in ["meadow", "volcanic"]):
		_draw_tile_details(coordinate, center, terrain, variant)




func shoreline_edges(coordinate: Vector2i) -> Array[int]:
	var edges: Array[int] = []
	var offsets := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for index: int in range(4):
		var neighbor: Dictionary = _tiles.get(coordinate + offsets[index], {})
		if not neighbor.is_empty() and str(neighbor.get("terrain", "")).to_lower() not in ["water", "ocean", "wetland", "swamp", "ice"]:
			edges.append(index)
	return edges


func _draw_shoreline(coordinate: Vector2i, diamond: PackedVector2Array) -> void:
	# Cached with terrain: no per-frame shoreline scans or particle allocations.
	for edge: int in shoreline_edges(coordinate):
		var start := diamond[edge]
		var end := diamond[(edge + 1) % 4]
		_canvas().draw_line(start, end, Color(0.35, 0.75, 0.77, 0.65), 5.0, true)
		_canvas().draw_line(start, end, Color(0.84, 0.94, 0.83, 0.7), 1.2, true)


func _draw_dynamic_tile_effects(coordinate: Vector2i, tile_data: Dictionary, center: Vector2) -> void:
	if _draw_detail_level > 0 and _water_profiles.has(coordinate) and posmod(coordinate.x * 13 + coordinate.y * 7, 3) == 0:
		_draw_water_waves(coordinate, center)
	var terrain := str(tile_data.get("terrain", "grass")).to_lower()
	var variant: int = int(tile_data.get("metadata", {}).get("variant", 0))
	if _draw_detail_level > 1 and terrain in ["grass", "forest", "wetland", "swamp", "savanna"]:
		_draw_tile_details(coordinate, center, terrain, variant)


func _draw_terrain_sprite(center: Vector2, terrain: String, variant: int, coordinate: Vector2i) -> bool:
	if _environment_atlas == null or _terrain_sprite_regions.is_empty():
		return false
	var sprite_key := {
		"forest": "grass",
		"mountain": "stone",
		"ocean": "water",
		"wetland": "water",
		"desert": "sand",
		"tundra": "snow",
		"ice": "snow",
		"meadow": "grass",
		"swamp": "water",
		"savanna": "sand",
		"volcanic": "stone"
	}.get(terrain, terrain) as String
	if not _terrain_sprite_regions.has(sprite_key):
		return false
	var values: Array = _terrain_sprite_regions[sprite_key]
	if values.size() != 4:
		return false
	var source := Rect2(float(values[0]), float(values[1]), float(values[2]), float(values[3]))
	var biome_tints := {
		"forest": Color("d7e4de"),
		"ocean": Color("c2d9e4"),
		"mountain": Color("d7e4de"),
		"meadow": Color("d8ffcf"),
		"swamp": Color("789b78"),
		"savanna": Color("e8c47b"),
		"volcanic": Color("756d72")
	}
	var tint: Color = biome_tints.get(terrain, Color.WHITE)
	var diamond := _diamond_at(center)
	var ground: Color = TERRAIN_COLORS.get(terrain, FALLBACK_COLOR)
	# Continuous low-frequency variation, not a checkerboard of different tiles.
	var variation := sin(float(coordinate.x) * 0.19 + float(coordinate.y) * 0.13) * 0.025
	ground = ground.lightened(variation)
	var cap_colors: PackedColorArray = _cap_color_cache.get(coordinate,PackedColorArray())
	if cap_colors.is_empty():
		for corner: int in range(4):
			var color := _blended_ground_color(coordinate,corner)
			color.a = 1.0
			cap_colors.append(color)
		_cap_color_cache[coordinate] = cap_colors
	_canvas().draw_polygon(diamond,cap_colors)
	# Sample INSIDE the top surface: never repeat the slab walls or transparent gutter.
	var surface := PackedVector2Array([Vector2(104, 61), Vector2(162, 96), Vector2(104, 132), Vector2(47, 96)])
	var uv := PackedVector2Array()
	var shift := posmod(coordinate.x * 17 + coordinate.y * 31 + variant, 4)
	for index: int in range(4):
		uv.append((source.position + surface[(index + shift) % 4]) / _environment_atlas.get_size())
	tint.a = 0.12
	if terrain in ["snow", "tundra", "ice", "water", "ocean", "wetland", "swamp"]:
		tint.a = 0.06
	elif terrain in ["stone", "mountain"]:
		tint.a = 0.3
	_canvas().draw_polygon(diamond, PackedColorArray([tint]), uv, _environment_atlas)
	return true


func _draw_layer_overlay(coordinate: Vector2i, diamond: PackedVector2Array, tile_data: Dictionary) -> void:
	var metadata: Dictionary = tile_data.get("metadata", {})
	var overlay := Color(0, 0, 0, 0)
	match _active_layer:
		"fertility":
			var fertility := clampf(float(metadata.get("fertility", 0.0)), 0.0, 1.0)
			overlay = Color(0.15, 0.95, 0.3, fertility * 0.62)
		"temperature":
			var temperature := clampf(float(metadata.get("temperature", 0.5)), 0.0, 1.0)
			overlay = Color(temperature, 0.15, 1.0 - temperature, 0.52)
		"humidity":
			var humidity := clampf(float(metadata.get("moisture", 0.5)), 0.0, 1.0)
			overlay = Color(0.1, 0.55, 1.0, humidity * 0.58)
		"resources":
			if _resource_positions.has(coordinate):
				overlay = Color(1.0, 0.72, 0.12, 0.55)
		"population":
			if _population_positions.has(coordinate):
				overlay = Color(0.2, 0.95, 0.9, minf(0.35 + float(_population_positions[coordinate]) * 0.12, 0.8))
	if overlay.a > 0.0:
		_canvas().draw_colored_polygon(diamond, overlay)


func _terrain_variant_color(base_color: Color, variant: int) -> Color:
	match variant:
		1: return base_color.lightened(0.045)
		2: return base_color.darkened(0.045)
		3: return base_color.lightened(0.085)
		_: return base_color


func _draw_tile_details(coordinate: Vector2i, center: Vector2, terrain: String, variant: int) -> void:
	var detail_seed: int = posmod(coordinate.x * 37 + coordinate.y * 61, 13)
	match terrain:
		"grass", "forest":
			if detail_seed < 5:
				var blade_color := Color("168e4c") if terrain == "grass" else Color("087a43")
				for offset: Vector2 in [Vector2(-12, 3), Vector2(-7, 5), Vector2(9, 2)]:
					var blade_push := _wind_vector() * _gust(center + offset, 2.0) * 2.4
					_canvas().draw_line(center + offset, center + offset + Vector2(2, -5) + blade_push, blade_color, 1.2)
			if detail_seed == 7:
				var flower_colors: Array[Color] = [Color("f5d76e"), Color("ef7f91"), Color("c69af1"), Color("f4f0e6")]
				var flower_color: Color = flower_colors[variant]
				for offset: Vector2 in [Vector2(-9, 1), Vector2(4, -2), Vector2(11, 3)]:
					_canvas().draw_circle(center + offset, 1.8, flower_color)
		"meadow":
			if detail_seed in [2, 7, 11]:
				var meadow_colors: Array[Color] = [Color("fff1a8"), Color("f7a6bd"), Color("b9a7ff"), Color("f5f1de")]
				for index: int in range(3):
					var offset := Vector2(-10 + index * 9, 1 + (index % 2) * 3)
					_canvas().draw_circle(center + offset, 1.5, meadow_colors[(variant + index) % meadow_colors.size()])
		"dirt", "desert", "sand":
			if detail_seed < 4:
				_canvas().draw_line(center + Vector2(-11, 1), center + Vector2(-4, 4), Color(0.35, 0.22, 0.12, 0.32), 1.0)
				_canvas().draw_circle(center + Vector2(10, 2), 1.5, Color(0.35, 0.22, 0.12, 0.3))
		"water", "ocean":
			var wave_color := Color(0.62, 0.88, 1.0, 0.55) if terrain == "water" else Color(0.35, 0.72, 0.96, 0.48)
			_canvas().draw_line(center + Vector2(-12, 1), center + Vector2(-2, -4), wave_color, 1.2)
			if detail_seed % 3 == 0:
				_canvas().draw_line(center + Vector2(5, 5), center + Vector2(13, 1), wave_color, 1.0)
		"wetland":
			if detail_seed < 5:
				for offset_x: float in [-10.0, -5.0, 8.0]:
					var reed_push := _wind_vector() * _gust(center + Vector2(offset_x, 0), 2.5) * 3.2
					_canvas().draw_line(center + Vector2(offset_x, 5), center + Vector2(offset_x + 2, -4) + reed_push, Color("356c45"), 1.4)
		"swamp":
			if detail_seed < 4:
				_canvas().draw_circle(center + Vector2(-7, 1), 3.0, Color("477d57"))
				_canvas().draw_line(center + Vector2(8, 5), center + Vector2(10, -5), Color("294f36"), 1.4)
		"savanna":
			if detail_seed < 4:
				for offset_x: float in [-9.0, 7.0]:
					_canvas().draw_line(center + Vector2(offset_x, 5), center + Vector2(offset_x + 3, -3), Color("8c6a2e"), 1.2)
		"volcanic":
			if detail_seed < 3:
				_canvas().draw_polyline(PackedVector2Array([center + Vector2(-11, 1), center + Vector2(-3, -2), center + Vector2(2, 3), center + Vector2(10, -1)]), Color("d85b35"), 1.5)
		"snow":
			if detail_seed < 5:
				_canvas().draw_circle(center + Vector2(-8, 1), 1.2, Color.WHITE)
				_canvas().draw_circle(center + Vector2(9, -1), 1.0, Color.WHITE)
		"ice":
			if detail_seed < 7:
				_canvas().draw_polyline(PackedVector2Array([center + Vector2(-10, -1), center + Vector2(-2, 2), center + Vector2(4, -3), center + Vector2(11, 1)]), Color(0.82, 0.97, 1.0, 0.75), 1.1)


func _cache_mountain_profiles() -> void:
	_mountain_profiles.clear()
	var patches: Dictionary = {}
	var remaining: Dictionary = {}
	for coordinate: Vector2i in _tiles:
		if str(_tiles[coordinate].get("terrain", "")).to_lower() == "mountain":
			remaining[coordinate] = true
	# Keep small connected ranges intact instead of splitting them into tiny
	# duplicate mountains when they happen to straddle a grid boundary.
	var seeds: Array = remaining.keys()
	seeds.sort_custom(_sort_coordinates)
	for seed: Vector2i in seeds:
		if not remaining.has(seed):
			continue
		var component: Array[Vector2i] = [seed]
		remaining.erase(seed)
		var cursor := 0
		while cursor < component.size():
			var point := component[cursor]
			cursor += 1
			for offset: Vector2i in NaturalDetails.OFFSETS:
				var adjacent := point + offset
				if remaining.has(adjacent):
					remaining.erase(adjacent)
					component.append(adjacent)
		if component.size() <= 144:
			patches[seed] = component
		else:
			for point: Vector2i in component:
				var patch := Vector2i(floori(float(point.x) / 8.0), floori(float(point.y) / 8.0))
				# String keys keep regional grid blocks separate from component keys.
				var key := "%d:%d" % [patch.x, patch.y]
				if not patches.has(key):
					patches[key] = []
				patches[key].append(point)
	for patch: Variant in patches:
		var points: Array = patches[patch]
		var center := Vector2.ZERO
		for point: Vector2i in points:
			center += Vector2(point)
		center /= float(points.size())
		var anchor: Vector2i = points[0]
		var best := INF
		for point: Vector2i in points:
			var score := Vector2(point).distance_squared_to(center)
			if score < best or (is_equal_approx(score, best) and _sort_coordinates(point, anchor)):
				anchor = point
				best = score
		var coverage := clampf(float(points.size()) / 48.0, 0.0, 1.0)
		# Preserve the source aspect ratio; the former fixed rectangle stretched
		# the range vertically. Broad ranges stand above nearby mature trees.
		var width := lerpf(180.0, 640.0, sqrt(coverage))
		var size := Vector2(width, width * _ridge_texture.get_height() / _ridge_texture.get_width())
		_mountain_profiles[anchor] = size


func _draw_mountain(coordinate: Vector2i, tile_center: Vector2, elevation: float) -> void:
	# A whole ridge represents a terrain patch, never a single tile.
	if _ridge_texture != null:
		if not _mountain_profiles.has(coordinate):
			return
		var size: Vector2 = _mountain_profiles[coordinate]
		_canvas().draw_texture_rect(_ridge_texture, Rect2(tile_center + Vector2(-size.x * 0.5, -size.y + 14), size), false)
		return
	var variation: int = posmod(coordinate.x * 17 + coordinate.y * 31, 11)
	var is_major_peak: bool = variation < 5 or elevation > 0.86
	var shadow_center := tile_center + Vector2(_sun_offset, 7)
	_canvas().draw_colored_polygon(PackedVector2Array([
		shadow_center + Vector2(-22, 0), shadow_center + Vector2(0, -8),
		shadow_center + Vector2(25, 0), shadow_center + Vector2(0, 10)
	]), Color(0.05, 0.09, 0.10, 0.25))

	if not is_major_peak:
		_draw_rock_peak(tile_center, 24.0, 19.0, float(variation - 5) * 1.5, false)
		return

	var height: float = 48.0 + clampf((elevation - 0.78) * 210.0, 0.0, 30.0)
	var width: float = 27.0 + float(variation % 3) * 3.0
	var lean: float = float(variation - 4) * 1.15
	_draw_rock_peak(tile_center, width, height, lean, true)

	# A smaller shoulder breaks up the repeated pyramid silhouette.
	var shoulder_side: float = -1.0 if variation % 2 == 0 else 1.0
	_draw_rock_peak(
		tile_center + Vector2(shoulder_side * 17.0, 3.0),
		16.0,
		height * 0.52,
		-lean * 0.4,
		false
	)


func _draw_rock_peak(base: Vector2, half_width: float, height: float, lean: float, snowy: bool) -> void:
	var peak := base + Vector2(lean, -height)
	var left := base + Vector2(-half_width, 5)
	var right := base + Vector2(half_width, 5)
	var foot := base + Vector2(2, 12)

	# Warm and cool faces create a readable low-poly rock mass.
	_canvas().draw_colored_polygon(PackedVector2Array([peak, left, foot]), Color("87949a"))
	_canvas().draw_colored_polygon(PackedVector2Array([peak, foot, right]), Color("3d4b53"))
	_canvas().draw_colored_polygon(PackedVector2Array([
		peak + Vector2(-2, height * 0.34), left + Vector2(7, -2), foot
	]), Color("6d7a80"))
	_canvas().draw_colored_polygon(PackedVector2Array([
		peak + Vector2(2, height * 0.43), foot, right + Vector2(-7, -1)
	]), Color("536169"))

	if snowy:
		var snow_depth: float = height * 0.27
		_canvas().draw_colored_polygon(PackedVector2Array([
			peak,
			peak + Vector2(-half_width * 0.31, snow_depth),
			peak + Vector2(-3, snow_depth * 0.72),
			peak + Vector2(2, snow_depth * 1.08),
			peak + Vector2(half_width * 0.34, snow_depth)
		]), Color("edf3f2"))


func _draw_highlight(coordinate: Vector2i, color: Color, width: float) -> void:
	if not _tiles.has(coordinate):
		return
	var diamond := _diamond_at(map_to_local(coordinate))
	var outline := PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]])
	_canvas().draw_polyline(outline, color, width, true)


func _draw_tree(tile_center: Vector2, growth: float, variant: int, produce_ratio: float) -> void:
	var wind_displacement := _wind_vector() * _gust(tile_center, 1.4) * 2.2 * growth
	tile_center += wind_displacement
	if variant == 1:
		_draw_conifer(tile_center, growth)
		return
	if variant == 2:
		_draw_deciduous_tree(tile_center, growth, produce_ratio)
		return
	var base := tile_center + Vector2(0, -tile_height * 0.15)
	var trunk_height := 8.0 + 15.0 * growth
	var crown_width := 7.0 + 11.0 * growth
	var crown_half_height := 3.0 + 5.0 * growth
	var crown_height := 9.0 + 15.0 * growth
	var trunk_top := base + Vector2(0, -trunk_height)

	# A small isometric ground shadow seats the tree on its terrain tile.
	_canvas().draw_colored_polygon(PackedVector2Array([
		base + Vector2(0, -4), base + Vector2(9, 0),
		base + Vector2(0, 4), base + Vector2(-9, 0)
	]), Color(0.0, 0.25, 0.12, 0.42))

	# Two trunk faces make the narrow rectangular trunk read as a solid prism.
	_canvas().draw_colored_polygon(PackedVector2Array([
		base + Vector2(-5, 0), base + Vector2(0, 3),
		trunk_top + Vector2(0, 3), trunk_top + Vector2(-5, 0)
	]), Color("704124"))
	_canvas().draw_colored_polygon(PackedVector2Array([
		base + Vector2(0, 3), base + Vector2(5, 0),
		trunk_top + Vector2(5, 0), trunk_top + Vector2(0, 3)
	]), Color("4f2b19"))

	# The canopy is a proper isometric cube matching the project's visual reference.
	var crown_center := trunk_top + Vector2(0, -(crown_height + crown_half_height))
	var crown_top := crown_center + Vector2(0, -crown_half_height)
	var crown_right := crown_center + Vector2(crown_width, 0)
	var crown_bottom := crown_center + Vector2(0, crown_half_height)
	var crown_left := crown_center + Vector2(-crown_width, 0)
	var crown_drop := Vector2(0, crown_height)

	_canvas().draw_colored_polygon(PackedVector2Array([
		crown_left, crown_bottom, crown_bottom + crown_drop, crown_left + crown_drop
	]), Color("006c34"))
	_canvas().draw_colored_polygon(PackedVector2Array([
		crown_bottom, crown_right, crown_right + crown_drop, crown_bottom + crown_drop
	]), Color("008a49"))
	_canvas().draw_colored_polygon(PackedVector2Array([
		crown_top, crown_right, crown_bottom, crown_left
	]), Color("239c67"))


func _draw_conifer(tile_center: Vector2, growth: float) -> void:
	var base := tile_center + Vector2(0, 4)
	var height: float = 28.0 + growth * 25.0
	_canvas().draw_line(base, base + Vector2(0, -height * 0.55), Color("56351f"), 4.0)
	for layer: int in range(3):
		var layer_y: float = -height + float(layer) * height * 0.23
		var half_width: float = 10.0 + float(layer) * 5.5 + growth * 3.0
		_canvas().draw_colored_polygon(PackedVector2Array([
			base + Vector2(0, layer_y),
			base + Vector2(half_width, layer_y + 18),
			base + Vector2(0, layer_y + 13),
			base + Vector2(-half_width, layer_y + 18)
		]), Color("08774b").lightened(float(layer) * 0.045))


func _draw_deciduous_tree(tile_center: Vector2, growth: float, produce_ratio: float) -> void:
	var base := tile_center + Vector2(0, 4)
	var trunk_top := base + Vector2(0, -(16.0 + growth * 14.0))
	_canvas().draw_line(base, trunk_top, Color("62402a"), 5.0)
	var radius: float = 10.0 + growth * 7.0
	_canvas().draw_circle(trunk_top + Vector2(-7, -4), radius * 0.75, Color("128550"))
	_canvas().draw_circle(trunk_top + Vector2(8, -5), radius * 0.78, Color("0b6f43"))
	_canvas().draw_circle(trunk_top + Vector2(0, -13), radius, Color("25a860"))
	var fruit_count: int = roundi(clampf(produce_ratio, 0.0, 1.0) * 7.0)
	var fruit_offsets: Array[Vector2] = [
		Vector2(-9, -12), Vector2(8, -15), Vector2(1, -23), Vector2(-13, -4),
		Vector2(13, -7), Vector2(-3, -7), Vector2(6, -3)
	]
	for index: int in range(fruit_count):
		_canvas().draw_circle(trunk_top + fruit_offsets[index], 2.2, Color("e5533d"))


func _draw_stone(tile_center: Vector2, capacity: float, variant: int) -> void:
	var size: float = clampf(capacity / 140.0, 0.65, 1.35)
	var base := tile_center + Vector2(0, 2)
	var top := base + Vector2(0, -14 * size)
	var left := base + Vector2(-13 * size, -5 * size)
	var right := base + Vector2(13 * size, -5 * size)
	var bottom := base + Vector2(0, 3)
	_canvas().draw_colored_polygon(PackedVector2Array([top, left, bottom]), Color("68747c"))
	_canvas().draw_colored_polygon(PackedVector2Array([top, right, bottom]), Color("536069"))
	_canvas().draw_colored_polygon(PackedVector2Array([
		top + Vector2(0, -5), right + Vector2(-3, -5), top, left + Vector2(3, -5)
	]), Color("aeb8bd"))
	if variant >= 2:
		var small_base := base + Vector2(12, 4)
		_canvas().draw_colored_polygon(PackedVector2Array([
			small_base + Vector2(0, -8), small_base + Vector2(8, -2),
			small_base + Vector2(1, 3), small_base + Vector2(-7, -2)
		]), Color("69767d"))


func _draw_plant(tile_center: Vector2, growth: float, variant: int) -> void:
	var base := tile_center + Vector2(0, 1)
	var height := 4.0 + 9.0 * growth
	var spread := 3.0 + 6.0 * growth
	var tip_push := _wind_vector() * _gust(tile_center, 2.8) * 3.2 * growth
	_canvas().draw_line(base, base + Vector2(0, -height) + tip_push, Color("356b2f"), 2.0)
	_canvas().draw_colored_polygon(PackedVector2Array([
		base + Vector2(0, -height) + tip_push, base + Vector2(spread, -height + 3) + tip_push,
		base + Vector2(0, -height + 6) + tip_push, base + Vector2(-spread, -height + 3) + tip_push
	]), Color("65bd4f"))
	var flower_colors: Array[Color] = [Color("f3c85b"), Color("e87991"), Color("b98ce8"), Color("f2eee2")]
	_canvas().draw_circle(base + Vector2(0, -height - 1) + tip_push, 2.2 + growth, flower_colors[variant])


func _draw_bush(tile_center: Vector2, growth: float, variant: int) -> void:
	var radius: float = 6.0 + growth * 5.0
	var base := tile_center + Vector2(0, 1) + _wind_vector() * _gust(tile_center, 1.7) * 1.8
	var bush_color := Color("2d9a4f") if variant % 2 == 0 else Color("3baa55")
	_canvas().draw_circle(base + Vector2(-8, -5), radius, bush_color.darkened(0.12))
	_canvas().draw_circle(base + Vector2(7, -6), radius * 0.95, bush_color.darkened(0.05))
	_canvas().draw_circle(base + Vector2(0, -11), radius * 1.1, bush_color)
	if variant >= 2:
		var berry_color := Color("e45d64") if variant == 2 else Color("7259c7")
		for offset: Vector2 in [Vector2(-6, -10), Vector2(4, -14), Vector2(8, -6)]:
			_canvas().draw_circle(base + offset, 1.8, berry_color)


func _draw_mushrooms(tile_center: Vector2, variant: int) -> void:
	var cap_colors: Array[Color] = [Color("dc5b45"), Color("e7a84a"), Color("b877d1"), Color("e9dfc6")]
	for offset: Vector2 in [Vector2(-8, 2), Vector2(2, -2), Vector2(9, 3)]:
		var height: float = 7.0 + float(posmod(int(offset.x) + variant, 4))
		_canvas().draw_line(tile_center + offset, tile_center + offset + Vector2(0, -height), Color("e3d6b7"), 2.4)
		_canvas().draw_circle(tile_center + offset + Vector2(0, -height), 4.0, cap_colors[variant])
		if variant == 0:
			_canvas().draw_circle(tile_center + offset + Vector2(-1, -height - 1), 0.8, Color.WHITE)


func _draw_log(tile_center: Vector2) -> void:
	var start := tile_center + Vector2(-17, 3)
	var finish := tile_center + Vector2(15, -6)
	_canvas().draw_line(start, finish, Color("70452a"), 10.0)
	_canvas().draw_circle(finish, 5.2, Color("c18a55"))
	_canvas().draw_circle(finish, 2.6, Color("815331"))
	_canvas().draw_line(start + Vector2(8, -3), start + Vector2(4, -12), Color("4e7b3b"), 2.0)


func _draw_stump(tile_center: Vector2) -> void:
	var base := tile_center + Vector2(0, 4)
	_canvas().draw_rect(Rect2(base + Vector2(-8, -12), Vector2(16, 13)), Color("70462b"))
	_canvas().draw_colored_polygon(PackedVector2Array([
		base + Vector2(0, -17), base + Vector2(9, -12),
		base + Vector2(0, -7), base + Vector2(-9, -12)
	]), Color("c28b52"))
	_canvas().draw_circle(base + Vector2(0, -12), 3.0, Color("80542f"), false, 1.2)


func _draw_reeds(tile_center: Vector2) -> void:
	for offset_x: float in [-9.0, -4.0, 1.0, 6.0, 11.0]:
		var height: float = 12.0 + fmod(abs(offset_x) * 2.0, 7.0)
		var push := _wind_vector() * _gust(tile_center + Vector2(offset_x, 0), 3.2) * 4.0
		_canvas().draw_line(tile_center + Vector2(offset_x, 5), tile_center + Vector2(offset_x + 2, 5 - height) + push, Color("47783b"), 1.8)
		_canvas().draw_line(tile_center + Vector2(offset_x + 2, 5 - height) + push, tile_center + Vector2(offset_x + 5, 8 - height) + push, Color("78a94c"), 1.5)


func _draw_lily(tile_center: Vector2, variant: int) -> void:
	var base := tile_center + Vector2(0, 2)
	_canvas().draw_colored_polygon(PackedVector2Array([
		base + Vector2(0, -5), base + Vector2(10, 0),
		base + Vector2(2, 5), base + Vector2(-9, 1)
	]), Color("4b9c52"))
	if variant >= 1:
		var flower_color := Color("f2a8cb") if variant % 2 == 1 else Color("f3e9cc")
		_canvas().draw_circle(base + Vector2(1, -4), 3.0, flower_color)


func _draw_structure(tile_center: Vector2, structure: Dictionary) -> void:
	_surface_coordinate = Vector2i(int(structure.get("x",0)),int(structure.get("y",0)))
	var progress: float = float(structure.get("progress_ratio", 0.0))
	var completed: bool = bool(structure.get("completed", false))
	var funded: bool = bool(structure.get("funded", true))
	var base := tile_center + Vector2(0, 2)
	var kind := str(structure.get("structure_type", "shelter")).to_lower()
	if completed and kind in ["shelter", "tent", "storage", "workbench"] and not bool(structure.get("market_stall", false)):
		var home_cell := Vector2i(int(structure.x),int(structure.y))
		if _selected_tile == home_cell or _selected_tile == home_cell + Vector2i(1,0):
			preload("res://scripts/world/InteriorVisuals.gd").draw(_canvas(),base,structure)
			var occupants := 0
			for resident: Dictionary in _entities:
				var home: Variant = resident.get("sleep_home_position")
				if not bool(resident.get("indoors",false)) or not home is Array or home != [int(structure.x),int(structure.y)]:
					continue
				var avatar := str(resident.get("visual_avatar", resident.get("avatar_id", "scout")))
				var spot := base + Vector2(-18+occupants*22,-5+occupants*7)
				_draw_agent_sprite(spot,"rest",_visual_seconds,avatar)
				occupants += 1
				if occupants >= 2:
					break
			return
	if kind == "bridge":
		var at := Vector2i(int(structure.x),int(structure.y))
		var along_x := true
		for axis: Vector2i in [Vector2i(1,0),Vector2i(0,1)]:
			var left: Dictionary = _tiles.get(at-axis,{})
			var right: Dictionary = _tiles.get(at+axis,{})
			if not left.is_empty() and not right.is_empty() and str(left.get("terrain","")).to_lower() not in ["water","ocean"] and str(right.get("terrain","")).to_lower() not in ["water","ocean"]:
				along_x = axis.x == 1
				break
		var axis := Vector2(tile_width*.5 if along_x else -tile_width*.5,tile_height*.5)
		var side := Vector2(11, -5.5) if along_x else Vector2(11,5.5)
		var length := 12 if completed else maxi(1,int(progress*12))
		for plank: int in range(length):
			var point := tile_center+axis*(float(plank)/11-.5)
			_canvas().draw_line(point-side,point+side,Color("ad8052"),4)
		if completed:
			for sign_value: int in [-1,1]:
				var offset := side*sign_value
				for post: int in range(3):
					var foot := tile_center+axis*(float(post)/2-.5)+offset
					_canvas().draw_line(foot,foot-Vector2(0,13),Color("68503a"),3)
				_canvas().draw_line(tile_center-axis*.5+offset-Vector2(0,11),tile_center+axis*.5+offset-Vector2(0,11),Color("94724c"),3)
		if bool(structure.get("crossing_closed",false)):
			_canvas().draw_line(tile_center+Vector2(-12,-9),tile_center+Vector2(12,3),Color("b87850"),4)
			_canvas().draw_line(tile_center+Vector2(-12,3),tile_center+Vector2(12,-9),Color("b87850"),4)
		return
	if kind == "road":
		_draw_connected_road(tile_center, structure, completed, progress)
		return
	if not completed:
		_draw_construction_site(base, structure, kind, progress, funded)
		return
	if kind == "storage" and bool(structure.get("market_stall",false)):
		var snow := float(_tiles.get(_surface_coordinate,{}).get("metadata",{}).get("snow_cover",0))
		preload("res://scripts/world/SeasonalVisuals.gd").stall(_canvas(),base,structure,_visual_seconds,_draw_detail_level,snow,_night_light)
		_draw_wear(base,structure)
		return
	if kind in ["campfire", "torch"] and float(structure.get("fuel", 0.0)) <= 0.0:
		for angle: int in range(0, 360, 45):
			var stone := base + Vector2.from_angle(deg_to_rad(angle)) * Vector2(13, 6)
			_canvas().draw_circle(stone, 4.0, Color("747778"))
		_canvas().draw_line(base + Vector2(-9, -4), base + Vector2(9, 2), Color("55483d"), 4.0)
		_canvas().draw_line(base + Vector2(-9, 2), base + Vector2(9, -4), Color("55483d"), 4.0)
		return
	if kind == "farm" or _draw_buildable_sprite(base, kind):
		if str(structure.get("food_storage","")) == "granary":
			for sack: int in range(3):
				var at := base+Vector2(-23+sack*8,2)
				_canvas().draw_circle(at,5,Color("a88c58"))
				_canvas().draw_line(at+Vector2(-3,-4),at+Vector2(3,-4),Color("67583e"),1.5)
		elif str(structure.get("food_storage","")) == "cellar":
			_canvas().draw_polygon(PackedVector2Array([base+Vector2(-29,0),base+Vector2(-18,-5),base+Vector2(-9,0),base+Vector2(-20,5)]),PackedColorArray([Color("67513d")]))
			_canvas().draw_line(base+Vector2(-25,0),base+Vector2(-17,3),Color("b5a48a"),2)
		preload("res://scripts/world/DomesticVisuals.gd").habitat(_canvas(),base,structure.get("animal_habitat",{}))
		if not structure.get("inventions",{}).is_empty():
			var fresh_water := false
			var river_water := false
			for offset: Vector2i in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
				if str(_tiles.get(_surface_coordinate+offset,{}).get("terrain", "")).to_lower() == "water":
					fresh_water = true
					river_water = river_water or bool(_tiles.get(_surface_coordinate+offset,{}).get("metadata",{}).get("river",false))
			preload("res://scripts/world/InventionVisuals.gd").draw(_canvas(),base,structure.get("inventions",{}),_visual_seconds,fresh_water,river_water)
		var door_age := _visual_seconds - float(_door_cues.get(_surface_coordinate, -100.0))
		if door_age < 1.4 and kind in ["shelter", "tent", "storage"]:
			preload("res://scripts/world/InteriorVisuals.gd").door(_canvas(), base+Vector2(21,2), sin(clampf(door_age/1.4,0,1)*PI))
		if kind in ["shelter","tent","storage","workbench"] and _weather == "RAIN" and _draw_detail_level > 0:
			var roof := _buildable_destination(base,kind,_buildable_region(kind))
			for drip: int in range(3):
				var phase := fposmod(_visual_seconds*1.8+drip*.31,1.0)
				var at := roof.position+Vector2(roof.size.x*(.22+drip*.25),roof.size.y*.52+phase*13)
				_canvas().draw_line(at,at+Vector2(_wind_vector().x*2,3),Color(.72,.84,.91,(1-phase)*.35),1)
		if kind in ["shelter","house","home"] and _draw_detail_level > 0 and _occupied_homes.has(Vector2i(int(structure.get("x",0)),int(structure.get("y",0)))):
			if not _night_light and _weather != "RAIN":
				# Occupied homes air linen during dry daylight; subtle wind only.
				var a := base+Vector2(31,-10)
				var b := base+Vector2(51,-2)
				_canvas().draw_line(a+Vector2(0,13),a,Color("6f6048"),1.5)
				_canvas().draw_line(b+Vector2(0,13),b,Color("6f6048"),1.5)
				_canvas().draw_line(a,b,Color("b2ab8e"),1)
				for cloth: int in range(2):
					var at := a.lerp(b,0.25+cloth*0.4)
					var sway := sin(_visual_seconds*1.4+cloth)*minf(_wind_speed*0.12,1.2)
					_canvas().draw_colored_polygon(PackedVector2Array([at,at+Vector2(5,2),at+Vector2(5+sway,9),at+Vector2(sway,7)]),Color("d1c7a6") if cloth == 0 else Color("a3b5b1"))
			if _night_light:
				_canvas().draw_circle(base + Vector2(-34,-54),8,Color(1.0,0.68,0.27,0.08))
				_canvas().draw_rect(Rect2(base+Vector2(-36,-58),Vector2(5,7)),Color(1.0,0.76,0.40,0.5))
			if _temperature_c < 12.0:
				for puff: int in range(3):
					var age := fposmod(_visual_seconds * 0.15 + puff / 3.0,1.0)
					var at := base + Vector2(31,-130) + _wind_vector()*age*12 + Vector2(0,-age*22)
					_canvas().draw_circle(at,2+age*4,Color(0.78,0.81,0.79,sin(age*PI)*0.12))
		if kind == "campfire":
			_draw_fire_physics(base + Vector2(0, -13), float(structure.get("fuel", 0.0)))
		elif kind == "farm":
			_draw_crop_motion(base, structure)
		_draw_wear(base,structure)
		return
	if kind == "torch":
		_canvas().draw_line(base, base + Vector2(0, -31), Color("694328"), 4.0)
		_draw_fire_physics(base + Vector2(0, -36), float(structure.get("fuel", 0.0)))


func _draw_construction_site(base: Vector2, structure: Dictionary, kind: String, progress: float, funded: bool) -> void:
	var required: Dictionary = structure.get("materials_required", {})
	var delivered: Dictionary = structure.get("materials_delivered", {})
	var required_total := 0.0
	var delivered_total := 0.0
	for material_key: String in required:
		required_total += float(required[material_key])
		delivered_total += minf(float(required[material_key]), float(delivered.get(material_key, 0.0)))
	var supply_ratio := delivered_total / maxf(required_total, 1.0)
	var stage := clampf(progress, 0.0, 1.0)
	# A stone footing stays visible throughout construction and anchors the site.
	_canvas().draw_colored_polygon(PackedVector2Array([
		base + Vector2(0, -7), base + Vector2(27, 1),
		base + Vector2(0, 11), base + Vector2(-27, 1)
	]), Color("6e716d"))
	for stone_index: int in range(6):
		var stone_at := base + Vector2(-19 + stone_index * 8, -2 + (stone_index % 2) * 5)
		_canvas().draw_line(stone_at, stone_at + Vector2(6, 2), Color("a8aaa2"), 2.5)
	# Delivered materials are physical piles, not a decorative completion badge.
	for pile: int in range(ceili(supply_ratio * 5.0)):
		var pile_at := base + Vector2(-31 + pile * 8, 7 - (pile % 2) * 4)
		_canvas().draw_line(pile_at, pile_at + Vector2(9, -3), Color("a66c3b"), 4.0)
		_canvas().draw_circle(pile_at + Vector2(9, -3), 2.0, Color("d2a46c"))
	if funded and stage > 0.0 and _buildables_atlas != null:
		var source := _buildable_region(kind)
		if source.size.x > 0.0:
			var destination := _buildable_destination(base, kind, source)
			var visible_height := maxf(1.0, source.size.y * stage)
			var source_slice := Rect2(source.position + Vector2(0, source.size.y - visible_height), Vector2(source.size.x, visible_height))
			var destination_slice := Rect2(destination.position + Vector2(0, destination.size.y * (1.0 - stage)), Vector2(destination.size.x, destination.size.y * stage))
			_canvas().draw_texture_rect_region(_buildables_atlas, destination_slice, source_slice, Color(1, 1, 1, 0.92))
	# Scaffolding communicates the current physical stage without replacing it.
	if funded:
		var beam_height := 15.0 + stage * 49.0
		for side: float in [-1.0, 1.0]:
			_canvas().draw_line(base + Vector2(side * 31, 4), base + Vector2(side * 31, -beam_height), Color("795033"), 3.0)
		_canvas().draw_line(base + Vector2(-33, -beam_height), base + Vector2(33, -beam_height), Color("b8844f"), 3.0)
		if stage > 0.35:
			_canvas().draw_line(base + Vector2(-31, -8), base + Vector2(31, -beam_height + 4), Color("9a693e"), 2.0)
	else:
		_canvas().draw_dashed_line(base + Vector2(-28, -10), base + Vector2(28, -10), Color("72d6bb"), 1.5, 5.0)
	_canvas().draw_rect(Rect2(base + Vector2(-28, 15), Vector2(56, 4)), Color("1b302e"))
	var shown_progress := stage if funded else supply_ratio
	_canvas().draw_rect(Rect2(base + Vector2(-27, 16), Vector2(54 * shown_progress, 2)), Color("dbbd80") if funded else Color("e6a25a"))


func _draw_buildable_sprite(base: Vector2, kind: String, modulate := Color.WHITE) -> bool:
	if _buildables_atlas == null:
		return false
	var source := _buildable_region(kind)
	if source.size.x <= 0.0:
		return false
	_draw_weather_sprite(_buildables_atlas, _buildable_destination(base, kind, source), source, modulate)
	return true


func _buildable_region(kind: String) -> Rect2:
	return CohesiveArt.region("structures", "shelter" if kind in ["house","home"] else kind)


func _buildable_destination(base: Vector2, kind: String, source: Rect2) -> Rect2:
	var height: float = preload("res://scripts/world/RealmStyle.gd").BUILDING_HEIGHTS.get(kind,82.0) as float
	var width := height * source.size.x / maxf(source.size.y, 1.0)
	return Rect2(base + Vector2(-width * 0.5, -height + 8.0), Vector2(width, height))


func _draw_wear(base: Vector2, structure: Dictionary) -> void:
	var damage := 1.0-clampf(float(structure.get("condition",100))/100.0,0,1)
	if damage < .15:
		return
	var kind := str(structure.get("structure_type","")).to_lower()
	if kind in ["shelter","storage","workbench","tent"] and not bool(structure.get("market_stall",false)):
		var roof := _buildable_destination(base,kind,_buildable_region(kind))
		var at := roof.position+roof.size*Vector2(.48,.38)
		_canvas().draw_colored_polygon(PackedVector2Array([at,at+Vector2(8,-3),at+Vector2(12,4),at+Vector2(4,7)]),Color(.15,.12,.09,damage*.85))
	for i: int in range(mini(4,int(damage*6))):
		var at := base+Vector2(-15+i*9,-10-i%2*7)
		_canvas().draw_polyline(PackedVector2Array([at,at+Vector2(3,-4),at+Vector2(1,-8)]),Color(.18,.14,.10,damage),1.5)
		_canvas().draw_line(at+Vector2(-2,8),at+Vector2(5,10),Color("897052"),2)

func _draw_crop_motion(base: Vector2, structure: Dictionary) -> void:
	_canvas().draw_colored_polygon(PackedVector2Array([base+Vector2(-32,-8),base+Vector2(0,-24),base+Vector2(32,-8),base+Vector2(0,8)]),Color("70543a"))
	for row: int in range(4):
		var a := base+Vector2(-24+row*8,-8-row*4)
		_canvas().draw_line(a,a+Vector2(24,12),Color("8c6d47"),2)
	var growth := clampf(float(structure.get("crop_growth", 0.0)), 0.0, 1.0)
	var ripe := float(structure.get("crop_food", 0.0)) > 0.0
	var crop := str(structure.get("crop_kind", "vegetables"))
	if ripe:
		growth = 1.0
	var stress := clampf(float(structure.get("crop_stress",0)),0,1)
	if growth <= 0.0:
		for i: int in range(6):
			var at := base+Vector2(-18+i%3*15,-12+i/3*8)
			_canvas().draw_line(at,at+Vector2(0,-2),Color("9c8b51"),1)
		return
	for index: int in range(12):
		var stem := base + Vector2(-21 + (index % 4) * 12, -16 + (index / 4) * 6)
		var push := _wind_vector() * _gust(stem, 2.0) * (1.0 + growth * 2.0)
		var tip := stem + Vector2(0, -3 - growth * 10) + push
		var tint := Color("d7b85c") if ripe and crop == "wheat" else Color("70a84c")
		tip += Vector2(stress*3,stress*6)
		if not ripe:
			tint = tint.lerp(Color("cfaa57"),.45) if _season=="AUTUMN" else tint.lerp(Color("bdcabe"),.55) if _season=="WINTER" else tint
		tint = tint.lerp(Color("9e8154"),stress)
		_canvas().draw_line(stem, tip, tint, 1.3)
		if crop == "wheat":
			for ear: int in range(3):
				var at := tip + Vector2(0, ear * 2.3)
				_canvas().draw_line(at, at+Vector2(-2.5,-2),tint,1.5)
				_canvas().draw_line(at, at+Vector2(2.5,-2),tint,1.5)
		else:
			_canvas().draw_circle(stem+Vector2(-2,-3)*growth,2.5*growth,Color("54804a"))
			_canvas().draw_circle(stem+Vector2(2,-4)*growth,2.8*growth,tint)
			if ripe:
				_canvas().draw_circle(stem+Vector2(0,-1),1.8,Color("bd8055") if crop == "roots" else Color("8eaa61"))


func _draw_fire_physics(origin: Vector2, fuel: float) -> void:
	if fuel <= 0.0:
		return
	if _night_light and _draw_detail_level > 0:
		for ring: int in range(3):
			_canvas().draw_circle(origin + Vector2(0, 10), 24.0 - ring * 6.0, Color(1.0, 0.57, 0.19, 0.025))
	var gust := _gust(origin, 1.8)
	var push := _wind_vector() * (3.0 + _wind_speed * 0.32) * gust
	var flicker := 1.0 + sin(_visual_seconds * 13.0 + origin.x * 0.03) * 0.18
	# Keep the flame convex even during a strong crosswind. A four-point flame can
	# fold over itself and fail Godot's polygon triangulation at high gust values.
	_canvas().draw_colored_polygon(PackedVector2Array([
		origin + Vector2(-5, 3),
		origin + Vector2(0, -15 * flicker) + push,
		origin + Vector2(6, 3)
	]), Color(1.0, 0.45, 0.08, 0.78))
	_canvas().draw_circle(origin + Vector2(0, -2), 3.2 * flicker, Color(1.0, 0.86, 0.28, 0.88))
	for index: int in range(3):
		var age := fmod(_visual_seconds * (0.55 + index * 0.08) + index * 0.31, 1.0)
		var smoke := origin + Vector2(0, -14) + _wind_vector() * age * (12.0 + _wind_speed) + Vector2(0, -age * 22.0)
		_canvas().draw_circle(smoke, 2.0 + age * 3.5, Color(0.38, 0.42, 0.42, (1.0 - age) * 0.28))


func _draw_animal(tile_center: Vector2, entity: Dictionary) -> void:
	var metadata_value: Variant = entity.get("metadata", {})
	var metadata: Dictionary = metadata_value if metadata_value is Dictionary else {}
	# Spawned/legacy animals carry a biome name; established homes carry an object.
	var home_value: Variant = metadata.get("habitat", {})
	var home: Dictionary = home_value if home_value is Dictionary else {}
	if not home.is_empty() and home.get("status", "") != "abandoned":
		var at := map_to_local(Vector2i(int(home.get("x", 0)), int(home.get("y", 0))))
		if home.get("kind") == "nest":
			at += Vector2(0, -25)
			preload("res://scripts/world/NestVisuals.gd").paint(_canvas(), at, int(home.get("eggs", 0)), float(home.get("progress", 4)) / 4)
		elif home.get("kind") in ["den", "burrow"]:
			_canvas().draw_set_transform(at, 0, Vector2(1, .6))
			_canvas().draw_circle(Vector2.ZERO, 10 if home.get("kind") == "den" else 6, Color("564c38"))
			_canvas().draw_circle(Vector2(0, -1), 5, Color("202723"))
			_canvas().draw_set_transform(Vector2.ZERO)
	if metadata.get("species", "") == "songbird":
		var target_height := float(metadata.get("altitude", 0))
		var height := float(_bird_heights.get(str(entity.get("id", "")), target_height))
		_canvas().draw_circle(tile_center, 3, Color(0, 0, 0, .18))
		var center := tile_center - Vector2(0, height)
		var flight := clampf(absf(height - target_height) / 6, 0, 1) if target_height < 35 else 1.0
		var flap := sin(_visual_seconds * 12) * 3 * flight
		var span := 2.0 + flight * 5 + flap
		_canvas().draw_colored_polygon(PackedVector2Array([center + Vector2(6, 0), center + Vector2(-5, -span), center + Vector2(-2, 0), center + Vector2(-5, span)]), Color("304c63"))
		if flight < .4:
			_canvas().draw_line(center + Vector2(-1, 1), center + Vector2(-1, 4), Color("bb9762"), 1)
		_canvas().draw_circle(center + Vector2(3, 0), 2, Color("e7b56f"))
		return
	if _animal_sprite_regions.is_empty():
		return
	var species := str(metadata.get("species", "rabbit")).to_lower()
	var domestic_moving := _simulation_running and float(_entity_motion_amounts.get(str(entity.get("id", "")),0)) > .04
	if preload("res://scripts/world/DomesticVisuals.gd").animal(_canvas(),tile_center,metadata,_visual_seconds,domestic_moving,float(_entity_facing.get(str(entity.get("id","")),1))):
		return
	if not _animal_sprite_regions.has(species):
		return
	var action := str(entity.get("action", metadata.get("state", "idle"))).to_lower()
	var species_animations: Dictionary = _animal_sprite_regions[species]
	var animal_atlas := _wildlife_atlas_2 if str(species_animations.get("atlas", "primary")) == "secondary" else _wildlife_atlas
	if animal_atlas == null:
		return
	var moving := action in ["move", "wander", "patrol", "regroup", "return_home", "seek_water", "seek_weather_shelter", "forage", "flee", "chase", "hunt", "migrate", "follow_parent"]
	var has_motion := _simulation_running and float(_entity_motion_amounts.get(str(entity.get("id", "")), 0.0)) > 0.04
	if moving and not has_motion:
		action = "idle"
		moving = false
	var animation_key := action if species_animations.has(action) else ("move" if moving else "idle")
	if action == "root" and species_animations.has("graze"):
		animation_key = "graze"
	if action in ["rest", "sleep"] and species_animations.has("sleep"):
		animation_key = "sleep"
	var frames: Array = species_animations.get(animation_key, species_animations.get("idle", []))
	if frames.is_empty():
		return
	var time_seconds := _visual_seconds
	var playback_rate := 1.35 if action == "flee" else (1.15 if action == "hunt" else 1.0)
	var entity_id := str(entity.get("id", ""))
	var phase := time_seconds * playback_rate + float(posmod(entity_id.hash(), 101)) / 17.0
	if moving:
		phase = float(_entity_stride_distances.get(entity_id, 0.0)) / 48.0 * 0.8
	var frame_index := animation_frame(phase, frames.size(), 0.8 if moving else 1.6)
	var values: Array = frames[frame_index]
	if values.size() != 4:
		return
	var source := animal_frame_region(values, str(species_animations.get("atlas", "primary")))
	var height := {
		"rabbit": 22.0, "duck": 23.0, "fox": 34.0, "goat": 46.0,
		"boar": 43.0, "wolf": 44.0, "deer": 61.0, "bear": 68.0
	}.get(species, 48.0) as float
	if action in ["sleep", "rest"]:
		height *= 0.84
	var width := height * source.size.x / maxf(source.size.y, 1.0)
	var bob := sin(phase * TAU / 0.8) * (2.6 if action == "flee" else (1.2 if moving else 0.15))
	if action in ["graze", "drink", "root", "feed"]:
		bob = 0.0 # Feeding poses keep their feet planted.
	var weather_shiver := sin(_visual_seconds * 18.0 + tile_center.x) * 0.8 if _temperature_c < 3.0 else 0.0
	# Wind may animate foliage; grounded animals must not slide off their feet.
	var base := tile_center + Vector2(weather_shiver, 5.0 + bob)
	NaturalDetails.shadow(_canvas(),tile_center,width*.28,_draw_detail_level)
	_canvas().draw_set_transform(base, 0.0, Vector2(float(_entity_facing.get(entity_id, 1.0)), 1.0))
	_canvas().draw_texture_rect_region(
		animal_atlas,
		Rect2(Vector2(-width * 0.5, -height + 4.0), Vector2(width, height)),
		source
	)
	_canvas().draw_set_transform(Vector2.ZERO)
	if action == "sleep":
		var rise := fposmod(phase * 0.45, 1.0)
		_canvas().draw_string(ThemeDB.fallback_font, base + Vector2(8, -height - rise * 13), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.7, 0.85, 1.0, 1.0 - rise))
	elif action == "drink" and _draw_detail_level > 0:
		var ripple := fposmod(phase, 1.0)
		_canvas().draw_arc(base + Vector2(10 * float(_entity_facing.get(entity_id, 1.0)), -2), 3 + ripple * 10, 0, TAU, 16, Color(0.6, 0.88, 1.0, (1 - ripple) * 0.55), 1.0)
	if action in ["graze", "drink", "root", "feed", "hunt", "sleep", "ruminate", "groom", "preen"]:
		var feedback_color := {
			"graze": Color("7ee0a4"), "drink": Color("70c8e8"),
			"root": Color("c58b58"), "feed": Color("e88962"),
			"hunt": Color("e88962"), "sleep": Color("a9b8d6")
		}.get(action, Color("d6e2dd")) as Color
		_canvas().draw_circle(base + Vector2(0, -height - 2), 3.0 + sin(phase) * 0.6, feedback_color)


func _draw_carcass(tile_center: Vector2, quantity: float, state: String) -> void:
	var scale_factor := clampf(quantity / 18.0, 0.45, 1.2)
	var color := Color("6f4235") if state == "fresh" else Color("665c4e")
	var base := tile_center + Vector2(0, 4)
	_canvas().draw_colored_polygon(PackedVector2Array([
		base + Vector2(-15, -3) * scale_factor,
		base + Vector2(-7, -10) * scale_factor,
		base + Vector2(11, -8) * scale_factor,
		base + Vector2(16, 0) * scale_factor,
		base + Vector2(3, 4) * scale_factor,
		base + Vector2(-11, 3) * scale_factor
	]), color)
	_canvas().draw_circle(base + Vector2(11, -6) * scale_factor, 3.5 * scale_factor, color.lightened(0.08))


func _draw_agent(tile_center: Vector2, entity: Dictionary) -> void:
	if not str(entity.get("infant_carried_by", "")).is_empty():
		return
	if not str(entity.get("carrying_infant", "")).is_empty():
		var carrier_avatar := str(entity.get("visual_avatar", entity.get("avatar_id", "scout")))
		var walking := float(_entity_motion_amounts.get(str(entity.get("id", "")), 0.0)) > 0.04
		var facing := float(_entity_facing.get(str(entity.get("id", "")), 1.0))
		_canvas().draw_set_transform(tile_center, 0, Vector2(facing, 1))
		if CitizenVisuals.has_native_action(carrier_avatar, "carry_infant"):
			_draw_agent_sprite(Vector2.ZERO, "carry_infant" if walking else "cradle", _visual_seconds, carrier_avatar)
		else:
			_draw_agent_sprite(Vector2.ZERO, "move" if walking else "idle", _visual_seconds, carrier_avatar, entity)
			_draw_agent_sprite(Vector2(9, -24), "idle", _visual_seconds, "family_infant")
		_canvas().draw_set_transform(Vector2.ZERO)
		return
	if not str(entity.get("carried_by", "")).is_empty():
		return
	if not str(entity.get("carrying_casualty", "")).is_empty():
		_draw_rescue_pair(tile_center, entity, false)
		return
	if bool(entity.get("underwater", false)):
		_canvas().draw_arc(tile_center, 16, 0, TAU, 24, Color(0.7, 0.9, 1, 0.5), 1.5)
		return
	if bool(entity.get("indoors", false)):
		if str(entity.get("action", "")) != "sleep":
			return
		var home_position: Variant = entity.get("sleep_home_position")
		if home_position is Array and home_position.size() == 2:
			var roof := map_to_local(Vector2i(int(home_position[0]), int(home_position[1])))
			var drift := fposmod(_visual_seconds * 0.4, 1.0)
			_canvas().draw_string(ThemeDB.fallback_font, roof + Vector2(8, -80 - drift * 12), "zzz", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.8, 0.94, 1.0, 1.0 - drift * 0.5))
		return
	var action := str(entity.get("action", "idle")).to_lower()
	var seasonal: Dictionary = entity.get("metadata",{}).get("seasonal_task",{})
	var seasonal_work := str(seasonal.get("kind","")) if action == "craft" and int(seasonal.get("progress",0))>0 else ""
	if seasonal_work in ["tend","harvest"]:
		action = "gather"
	elif seasonal_work in ["repair","build_market"]:
		action = "build"
	if action == "shared_meal":
		var bowl := tile_center + Vector2(14, -19)
		_canvas().draw_arc(bowl, 7, 0, PI, 12, Color("c99561"), 4)
		var spoon := bowl + Vector2(-4, -5 - (sin(_visual_seconds * 4) + 1) * 5)
		_canvas().draw_line(bowl + Vector2(3, 0), spoon, Color("e8d1a0"), 2, true)
	var action_target: Dictionary = entity.get("action_target", {})
	if action == "hunt" and not CitizenVisuals.has_native_action(str(entity.get("avatar_id", "scout")), "hunt"):
		var thrust := maxf(0.0, sin(_visual_seconds * 8.0)) * 13.0
		var grip := tile_center + Vector2(8 + thrust, -24)
		_canvas().draw_line(grip - Vector2(15, -5), grip + Vector2(24, -8), Color("a77947"), 3, true)
		_canvas().draw_colored_polygon(PackedVector2Array([grip + Vector2(24, -12), grip + Vector2(33, -11), grip + Vector2(24, -5)]), Color("b9c6ca"))
	if action == "fish" and action_target.has("water_x") and int(entity.get("x", 0)) == int(action_target.get("x", -1)) and int(entity.get("y", 0)) == int(action_target.get("y", -1)):
		var bobber := map_to_local(Vector2i(int(action_target.water_x), int(action_target.water_y))) + Vector2(0, sin(_visual_seconds * 3) * 2)
		var hand := tile_center + Vector2(8, -24)
		var tip := hand + (bobber - hand).normalized() * 32 + Vector2(0, -25 + sin(_visual_seconds * 2))
		_canvas().draw_line(hand, tip, Color("bd9158"), 3, true)
		_canvas().draw_polyline(PackedVector2Array([tip, (tip + bobber) * .5 + Vector2(0, 10), bobber]), Color("cbd6c7"), 1, true)
		_canvas().draw_circle(bobber, 2.5, Color("e58158"))
		var ring := fposmod(_visual_seconds * .7, 1)
		_canvas().draw_arc(bobber, 3 + ring * 8, 0, TAU, 16, Color(.8, .94, 1, (1-ring)*.5), 1)
	elif action == "cook" and int(entity.get("x", 0)) == int(action_target.get("x", -1)) and int(entity.get("y", 0)) == int(action_target.get("y", -1)):
		var pan := tile_center + Vector2(18, -16)
		_canvas().draw_line(tile_center + Vector2(3, -20), pan, Color("b79560"), 3)
		_canvas().draw_arc(pan, 9, 0, PI, 12, Color("45434c"), 4)
		for puff in range(3):
			var age := fposmod(_visual_seconds * .6 + puff * .33, 1)
			_canvas().draw_circle(pan + Vector2(sin(age*5)*3, -age*25), 2+age*3, Color(.85, .88, .86, (1-age)*.4))
	if action in ["gather", "chop", "pluck"] and action_target.has("x") and action_target.has("y"):
		var at_interaction_tile := (
			absi(int(entity.get("x", 0)) - int(action_target["x"])) <= 1
			and absi(int(entity.get("y", 0)) - int(action_target["y"])) <= 1
		)
		if not at_interaction_tile:
			action = "move"
	if action == "gather" and str(action_target.get("resource_type", "")).to_lower() == "stone":
		action = "mine"
	var entity_key := str(entity.get("id", ""))
	if float(_entity_motion_amounts.get(entity_key, 0.0)) > 0.04:
		action = "move"
	if action == "move" and float(_entity_motion_amounts.get(entity_key, 0.0)) <= 0.04:
		action = "idle"
	if action in ["idle", "play", "caregiving"] and bool(entity.get("teaching_animation", false)) and str(entity.get("visual_avatar", entity.get("avatar_id", ""))) == "scout":
		action = "teach"
	var phase := _visual_seconds + float(abs(str(entity.get("id", "")).hash()) % 19)
	if action == "move":
		phase = float(_entity_stride_distances.get(entity_key, 0.0)) / 40.0 * 0.8
	# Travel cycles follow ground distance; work starts at the beginning of its action.
	if action in ["chop", "gather", "pluck", "mine", "build", "craft"]:
		phase = _visual_seconds - float(_action_clocks.get(entity_key,{}).get("started",_visual_seconds))
	var working := action in ["chop", "gather", "pluck", "mine", "build", "craft"]
	# Resting feet remain grounded; walking phase follows measured distance.
	var bob := (1.0-cos(phase * TAU / 1.2)) * .35 if working else 0.0
	var weather_shiver := sin(_visual_seconds * 19.0 + tile_center.y) * 0.75 if _temperature_c < 3.0 else 0.0
	var base := tile_center + Vector2(weather_shiver, 3 + bob)
	var is_player: bool = "player" in entity.get("tags", [])
	# The source sprite supplies the character; code adds only world-space feedback.
	NaturalDetails.shadow(_canvas(),tile_center+Vector2(_sun_offset*.3,0),13,_draw_detail_level)
	var facing := float(_entity_facing.get(entity_key, 1.0))
	if working and action_target.has("x") and action_target.has("y"):
		var contact := map_to_local(Vector2i(int(action_target["x"]), int(action_target["y"])))
		if absf(contact.x - base.x) > 1:
			facing = signf(contact.x - base.x)
	_canvas().draw_set_transform(base, 0.0, Vector2(facing, 1.0))
	var inventory: Dictionary = entity.get("inventory", {}) if entity.get("inventory") is Dictionary else {}
	var items: Dictionary = inventory.get("items", {})
	var carrying_wood := action == "move" and float(items.get("wood", 0)) > 0
	var travel_mode := str(entity.get("travel_mode", "walk"))
	if travel_mode == "swim" and CitizenVisuals.has_native_action(str(entity.get("avatar_id", "scout")), "swim"):
		_draw_agent_sprite(Vector2.ZERO, "swim", phase, str(entity.get("visual_avatar", entity.avatar_id)))
	elif travel_mode == "swim":
		var swim_row: int = CITIZEN_AQUATIC_ROWS.get(str(entity.get("avatar_id", "scout")), 0)
		_water_asset(_swim_texture, int(_visual_seconds * 8) % 6, swim_row, 6, 8, Vector2(0, -13), Vector2(100, 100))
	else:
		var avatar := str(entity.get("visual_avatar", entity.get("avatar_id", "scout")))
		var pose := "move" if travel_mode == "boat" else "carry" if carrying_wood and avatar in ["adult_male", "adult_female"] else action
		var transfer: Dictionary = _cargo_cues.get(entity_key,{})
		var transferring := not transfer.is_empty() and _visual_seconds-float(transfer.started) < 1.2
		if transferring:
			pose = "craft"
			phase = _visual_seconds-float(transfer.started)
		var back := bool(_entity_back.get(entity_key, false))
		if travel_mode == "walk" and action == "move" and not transferring:
			if back and CitizenVisuals.has_native_action(avatar, pose + "_back"):
				pose += "_back"
			var elapsed := _visual_seconds - float(_entity_turns.get(entity_key, -10.0))
			if not carrying_wood and elapsed < .24 and CitizenVisuals.has_native_action(avatar, "turn"):
				pose = "turn"
				phase = clampf(elapsed / .24 if back else 1.0 - elapsed / .24, 0, .999)
		_draw_agent_sprite(Vector2.ZERO, pose, phase, avatar, entity)
	if not seasonal_work.is_empty():
		preload("res://scripts/world/SeasonalVisuals.gd").work(_canvas(),seasonal_work,phase,_draw_detail_level)
	if travel_mode == "swim":
		_canvas().draw_set_transform(base, 0.0, Vector2(facing, 1))
		_canvas().draw_arc(Vector2(0, -5), 24 + sin(phase * 5) * 3, 0, PI, 20, Color("a8dfe6"), 2)
	elif travel_mode == "boat":
		if not bool(entity.get("metadata", {}).get("aboard", false)):
			_draw_buildable_sprite(Vector2(0,8), "boat")
		_canvas().draw_arc(Vector2(0, 8), 38, 0.1, PI - 0.1, 20, Color(0.7, 0.9, 1, 0.6), 1.5)
	if action == "move" and travel_mode == "walk" and not (carrying_wood and str(entity.get("visual_avatar",entity.get("avatar_id", ""))) in ["adult_male","adult_female"]):
		_draw_carried_material(entity)
	_canvas().draw_set_transform(Vector2.ZERO)
	if action == "sleep":
		var sleep_phase := fposmod(_visual_seconds * 0.55, 1.0)
		_canvas().draw_string(ThemeDB.fallback_font, base + Vector2(14 + sleep_phase * 6.0, -47 - sleep_phase * 10.0), "Z", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.72, 0.9, 1.0, 1.0 - sleep_phase * 0.65))
	if action == "socialize":
		for dot: int in range(3):
			_canvas().draw_circle(base + Vector2(-7 + dot * 7, -74 + sin(_visual_seconds * 3 + dot) * 2), 2.0, Color("e8dfbd"))
	if bool(entity.get("care_animation", false)) or bool(entity.get("teaching_animation", false)):
		var teaching := bool(entity.get("teaching_animation", false))
		var pulse := sin(_visual_seconds * 3.0) * 2.0
		_canvas().draw_circle(base + Vector2(15, -54 + pulse), 9, Color("173b46"))
		_canvas().draw_string(ThemeDB.fallback_font, base + Vector2(10, -50 + pulse), "?" if teaching else "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("94e5c0"))
	if is_player:
		_canvas().draw_string(ThemeDB.fallback_font, base + Vector2(-42, -76), str(entity.get("name", "AITIZEN")), HORIZONTAL_ALIGNMENT_CENTER, 84, 10, Color("e8f6f1"))
	if working:
		_draw_work_feedback(entity, action, phase)
		var action_color := {
			"chop": Color("e6a25a"),
			"gather": Color("77c98d"),
			"pluck": Color("e56f75"),
			"build": Color("e7c36c"),
			"craft": Color("75b9d3"),
			"mine": Color("aeb9c0")
		}.get(action, Color("aebfc4")) as Color
		var progress: float = clampf(float(entity.get("action_progress", 0.0)), 0.0, 1.0)
		_canvas().draw_rect(Rect2(base + Vector2(-17, -64), Vector2(34, 4)), Color("102027"))
		_canvas().draw_rect(Rect2(base + Vector2(-16, -63), Vector2(32 * progress, 2)), action_color)


func _draw_rescue_pair(center: Vector2, entity: Dictionary, towing: bool) -> void:
	# A dedicated four-pose carry/tow cycle composites the actual two appearances.
	var key := str(entity.get("id", ""))
	var moving := float(_entity_motion_amounts.get(key, 0.0)) > 0.02
	var cycle := _visual_seconds * 5.0 if moving or towing else 0.0
	var pose := int(cycle) % 4
	var lift: float = [0.0, -2.0, 0.0, 1.5][pose]
	var facing := float(_entity_facing.get(key, 1.0))
	_canvas().draw_set_transform(center + Vector2(0, lift), 0, Vector2(facing, 1))
	var avatar := str(entity.get("visual_avatar", entity.get("avatar_id", "scout")))
	if towing and not CitizenVisuals.has_native_action(avatar, "swim") and _swim_texture != null:
		_water_asset(_swim_texture, int(_visual_seconds * 8) % 6, int(CITIZEN_AQUATIC_ROWS.get(avatar, 0)), 6, 8, Vector2(-15, -31), Vector2(100, 100))
	else:
		_draw_agent_sprite(Vector2.ZERO, "swim" if towing else "move" if moving else "idle", cycle * 0.16, avatar, entity)
	var passenger_offset := Vector2(-29, -12) if towing else Vector2(9, -18)
	_canvas().draw_set_transform(center + Vector2(passenger_offset.x * facing, passenger_offset.y + lift), sin(cycle * PI * .5) * .04, Vector2(facing * .72, .72))
	_draw_agent_sprite(Vector2.ZERO, "sleep", 0, str(entity.get("carried_avatar", "scout")))
	_canvas().draw_set_transform(center + Vector2(0, lift), 0, Vector2(facing, 1))
	# Supporting forearms remain in front of the passenger, unlike ordinary walking.
	_canvas().draw_polyline(PackedVector2Array([Vector2(-10, -27), Vector2(-15, -40), Vector2(-4, -44)]) if not towing else PackedVector2Array([Vector2(-9, -19), Vector2(-20, -15), Vector2(-28, -16)]), Color("bc956f"), 4, true)
	if towing:
		_canvas().draw_arc(Vector2(12, 0), 20 + pose, 0, PI, 16, Color(.7, .9, 1, .5), 1.5)
	_canvas().draw_set_transform(Vector2.ZERO)
	_canvas().draw_rect(Rect2(center + Vector2(-29, -101), Vector2(58, 18)), Color("102827"))
	_canvas().draw_string(ThemeDB.fallback_font, center + Vector2(-24, -88), "RESCUE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffcf8a"))


func _draw_carried_material(entity: Dictionary) -> void:
	# Visible cargo follows the same transform as its carrier and uses real stock.
	var inventory: Dictionary = entity.get("inventory", {}) if entity.get("inventory") is Dictionary else {}
	var items: Dictionary = inventory.get("items", {})
	if float(items.get("wood", 0)) > 0:
		for index: int in range(mini(3, ceili(float(items["wood"]) / 5.0))):
			var start := Vector2(-9, -23 - index * 2.5)
			_canvas().draw_line(start, start + Vector2(14, 3), Color("845333"), 2.5)
			_canvas().draw_circle(start + Vector2(14, 3), 1.3, Color("cfa873"))
	elif float(items.get("stone", 0)) > 0:
		_canvas().draw_texture_rect_region(CohesiveArt.texture("items"),Rect2(-8,-29,12,12),CohesiveArt.region("items","stone"))
	elif float(items.get("food", 0)) + float(items.get("fruit", 0)) >= 3:
		_canvas().draw_texture_rect_region(CohesiveArt.texture("items"),Rect2(-8,-29,13,13),CohesiveArt.region("items","fruit"))


func work_effect_origin(entity: Dictionary) -> Variant:
	var target: Dictionary = entity.get("action_target", {})
	var resource: Dictionary = _effect_resources.get(str(target.get("resource_id", "")), {})
	if resource.is_empty():
		return null
	var source := Vector2i(int(entity.get("x", 0)), int(entity.get("y", 0)))
	var destination := Vector2i(int(resource.get("x", 0)), int(resource.get("y", 0)))
	if absi(source.x - destination.x) > 1 or absi(source.y - destination.y) > 1:
		return null
	return map_to_local(destination)


func _draw_work_feedback(entity: Dictionary, action: String, phase: float) -> void:
	if _draw_detail_level < 1 or action not in ["chop", "mine", "gather", "pluck"]:
		return
	var origin_value: Variant = work_effect_origin(entity)
	if origin_value == null:
		return
	var origin: Vector2 = origin_value
	if action == "pluck":
		# Fruit travels from the actual canopy to the citizen's hand, not from empty air.
		var hand := map_to_local(Vector2i(int(entity.get("x", 0)), int(entity.get("y", 0)))) + Vector2(0, -30)
		var travel := fposmod(phase / 1.2, 1.0)
		var fruit := (origin + Vector2(0, -62)).lerp(hand, travel)
		fruit.y -= sin(travel * PI) * 9
		_canvas().draw_circle(fruit, 2.5, Color("d66a49"))
		_canvas().draw_line(fruit + Vector2(0, -2), fruit + Vector2(1, -5), Color("648e45"), 1)
		return
	var tint := Color("d8ab70") if action == "chop" else Color("c4cbd0")
	if action in ["gather", "pluck"]:
		tint = Color("9fce78")
	# Fixed-cost world-space flecks; no particles/nodes allocated per frame.
	for index: int in range(4):
		var age := fposmod(phase / 1.2 - .48, 1.0)
		if age > .35:
			continue
		age /= .35
		var offset := Vector2((float(index) - 1.5) * age * 13.0, -sin(age * PI) * 15.0)
		_canvas().draw_circle(origin + Vector2(0, -8) + offset, 1.6 - age * 0.7, Color(tint, (1.0 - age) * 0.85))


func _walking_position(key: String, at: Vector2) -> Vector2:
	# On a diagonal, bilinear sampling pulls in the two unvisited corners.
	# Follow the actual step endpoints so a neighbouring ravine cannot sink feet.
	if not is_equal_approx(at.x,roundf(at.x)) and not is_equal_approx(at.y,roundf(at.y)):
		var start: Vector2 = _entity_segment_starts.get(key,at)
		var end: Vector2 = _entity_target_positions.get(key,at)
		var step := end-start
		if step.length_squared() > .00001:
			var progress := clampf((at-start).dot(step)/step.length_squared(),0,1)
			return _map_vector_to_local(start).lerp(_map_vector_to_local(end),progress)
	return _map_vector_to_local(at)


func _map_vector_to_local(map_position: Vector2) -> Vector2:
	return Vector2(
		(map_position.x - map_position.y) * tile_width * 0.5,
		(map_position.x + map_position.y) * tile_height * 0.5 - _surface_height(map_position)
	)


static func animation_frame(seconds: float, frame_count: int, cycle_seconds: float) -> int:
	if frame_count <= 1:
		return 0
	# Quantize once, into source frames. A second 24 Hz quantization delays
	# foot contacts and produces uneven frame durations in eight-frame cycles.
	var duration := maxf(cycle_seconds, 0.1)
	return int(floorf(fposmod(seconds, duration) / duration * frame_count + 0.00001)) % frame_count


func _speech_bubble_style() -> StyleBoxFlat:
	if _speech_style == null:
		_speech_style = StyleBoxFlat.new()
		_speech_style.bg_color = Color("e4ead6")
		_speech_style.set_corner_radius_all(7)
	return _speech_style

func _draw_agent_sprite(base: Vector2, action: String, phase: float, avatar_id := "scout", person: Dictionary = {}) -> void:
	var identity_frames := CitizenVisuals.action_frames(avatar_id, action)
	if not identity_frames.is_empty():
		var cycle := 0.8 if action in ["move", "move_back", "carry", "carry_back", "walk", "run"] else 2.4 if action in ["sleep", "rest", "idle"] else 1.2
		var frame_index := mini(int(phase * identity_frames.size()), identity_frames.size()-1) if action == "turn" else animation_frame(phase, identity_frames.size(), cycle)
		var frame: Array = identity_frames[frame_index]
		var ratio := CitizenVisuals.scale_for(avatar_id, action)
		var source := Rect2(frame[0], frame[1], frame[2], frame[3])
		# Very small chest expansion, anchored at the existing foot pivot.
		var breath := 1.0 + sin(phase * TAU / 3.6) * .006 if action in ["idle","rest"] else 1.0
		var sprite_size := source.size * ratio * Vector2(1,breath)
		var destination := Rect2(base + Vector2(float(frame[4])*ratio, -sprite_size.y), sprite_size)
		var sheet := CitizenVisuals.texture(avatar_id, action)
		if avatar_id.begins_with("adult_") and not person.is_empty():
			var look: Dictionary = person.appearance if person.get("appearance") is Dictionary else {"base":avatar_id}
			var gear := str(person.get("visible_gear",""))
			if gear.is_empty() and person.get("inventory") is Dictionary:
				for item in ["stone_pickaxe","stone_axe","basket"]:
					if person.inventory.get("items",{}).get(item,0)>=1:
						gear = item
						break
			preload("res://scripts/world/Wardrobe.gd").apply(_canvas(),sheet,source,look,_season,str(person.get("profession","")).to_lower(),gear)
		_canvas().draw_texture_rect_region(sheet, destination, source)
		return
	var resolved_avatar := avatar_id if avatar_id in CITIZEN_AVATAR_ORDER else "scout"
	var tint: Color = Color.WHITE if resolved_avatar == "scout" else Color.WHITE.lerp(CITIZEN_AVATAR_TINTS[resolved_avatar], 0.5)
	if action in ["sleep", "rest"]:
		var sleep_texture := preload("res://assets/pixel_art/citizen_sleep_v2_12f.png")
		var cell := Vector2(sleep_texture.get_size()) / Vector2(4, 3)
		var frame := animation_frame(phase, 12, 2.4)
		var source := Rect2(Vector2(frame % 4, floori(float(frame) / 4.0)) * cell, cell)
		_canvas().draw_texture_rect_region(sleep_texture, Rect2(base + Vector2(-32, -37), Vector2(64, 43)), source, tint)
		return
	if _sprite_atlas == null or _agent_sprite_regions.is_empty():
		return
	var animation_key := action if _agent_sprite_regions.has(action) else "idle"
	if action in ["walk", "run"]:
		animation_key = "move"
	var frames: Array = _agent_sprite_regions.get(animation_key, [])
	if frames.is_empty():
		return
	var frame_index := animation_frame(phase, frames.size(), 0.8 if animation_key == "move" else 1.2)
	var values: Array = frames[frame_index]
	var source := Rect2(float(values[0]), float(values[1]), float(values[2]), float(values[3]))
	var size := Vector2(68.0 * source.size.x / maxf(source.size.y, 1.0), 68.0)
	_canvas().draw_texture_rect_region(_sprite_atlas, Rect2(base + Vector2(-size.x * 0.5, -size.y + 3), size), source, tint)


func _load_sprite_atlas_config() -> void:
	var file := FileAccess.open("res://config/sprite_atlas.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		return
	var config: Dictionary = parsed
	_sprite_atlas = load(str(config.get("texture", ""))) as Texture2D
	_citizen_roster = load("res://assets/pixel_art/citizen_roster_v1.png") as Texture2D
	_buildables_atlas = CohesiveArt.texture("structures")
	_resource_atlas = CohesiveArt.texture("resources")
	_agent_sprite_regions = config.get("agent_animations", {})
	_environment_atlas = load(str(config.get("environment_texture", ""))) as Texture2D
	_resource_sprite_regions = CohesiveArt.regions("resources")
	_terrain_sprite_regions = config.get("terrain_sprites", {})
	_expansion_atlas = load(str(config.get("expansion_texture", ""))) as Texture2D
	_wildlife_atlas = load(str(config.get("wildlife_texture", ""))) as Texture2D
	_wildlife_atlas_2 = load(str(config.get("wildlife_texture_2", ""))) as Texture2D
	_expansion_terrain_regions = config.get("expansion_terrain_sprites", {})
	_expansion_resource_regions = config.get("expansion_resource_sprites", {})
	_animal_sprite_regions = config.get("animal_animations", {})


func _draw_resource_sprite(tile_center: Vector2, resource: Dictionary) -> bool:
	_surface_coordinate = Vector2i(int(resource.get("x",0)),int(resource.get("y",0)))
	var resource_type := str(resource.get("type", "")).to_lower()
	if _expansion_atlas != null and _expansion_resource_regions.has(resource_type) and resource_type not in ["ore","clay"]:
		var expansion_values: Array = _expansion_resource_regions[resource_type]
		if expansion_values.size() == 4:
			var expansion_source := Rect2(
				float(expansion_values[0]), float(expansion_values[1]),
				float(expansion_values[2]), float(expansion_values[3])
			)
			var expansion_height := {
				"ore": 34.0, "clay": 24.0, "cactus": 54.0, "herb": 22.0
			}.get(resource_type, 42.0) as float
			var expansion_width := expansion_height * expansion_source.size.x / maxf(expansion_source.size.y, 1.0)
			_draw_weather_sprite(
				_expansion_atlas,
				Rect2(tile_center + Vector2(-expansion_width * 0.5, -expansion_height + 7.0), Vector2(expansion_width, expansion_height)),
				expansion_source
			)
			return true
	if _resource_atlas == null or _resource_sprite_regions.is_empty():
		return false
	var sprite_key := resource_type
	var height := 42.0
	match resource_type:
		"tree":
			var growth := float(resource.get("growth", 1.0))
			var produce := float(resource.get("produce_quantity", 0.0))
			var variant := int(resource.get("variant", 0))
			var visual_state := str(resource.get("visual_state", "standing"))
			height = (95.0 + growth * 48.0) * (0.88 + _seabed_random(Vector2i(int(resource.get("x", 0)), int(resource.get("y", 0))), 121) * 0.24)
			if visual_state == "stump":
				sprite_key = "stump"
				height = 44.0
			elif visual_state == "sapling":
				sprite_key = "tree_young"
				height = 60.0
			elif produce > 0.5:
				sprite_key = "tree_fruit"
			elif growth < 0.42:
				sprite_key = "tree_young"
			elif variant == 1:
				sprite_key = "tree_conifer_mature" if growth > 0.72 else "tree_conifer"
			else:
				sprite_key = "tree_mature" if growth > 0.72 else "tree_deciduous"
		"stone":
			sprite_key = "stone_large" if float(resource.get("capacity", 0.0)) > 120.0 else "stone"
			var remaining := clampf(float(resource.get("quantity", 0.0)) / maxf(float(resource.get("capacity", 1.0)), 1.0), 0.0, 1.0)
			height = lerpf(18.0, 42.0, sqrt(remaining))
		"bush":
			sprite_key = "bush_fruit" if float(resource.get("produce_quantity", 0.0)) > 0.5 else "bush"
			height = 38.0
		"ore", "clay":
			height = 34.0 if resource_type == "ore" else 24.0
		"plant", "mushroom", "log", "stump":
			height = (18.0 if resource_type == "mushroom" else 25.0) if resource_type in ["plant", "mushroom"] else 34.0
		_:
			return false
	if not _resource_sprite_regions.has(sprite_key):
		return false
	var values: Array = _resource_sprite_regions[sprite_key]
	if values.size() != 4:
		return false
	var source := Rect2(float(values[0]), float(values[1]), float(values[2]), float(values[3]))
	var width := height * source.size.x / maxf(source.size.y, 1.0)
	var destination := Rect2(tile_center + Vector2(-width * 0.5, -height + 7.0), Vector2(width, height))
	if _active_mining.has(str(resource.get("id", ""))):
		var impact := fmod(_visual_seconds, 0.5) / 0.5
		destination.position.x += sin(impact * TAU) * (1.0 - impact) * 1.5
		for chip: int in range(4):
			var direction := Vector2.from_angle(-2.8 + chip * 0.7)
			var point := tile_center + Vector2(0, -10) + direction * impact * 19 + Vector2(0, impact * impact * 12)
			_canvas().draw_circle(point, 1.5, Color(0.8, 0.83, 0.8, 1.0 - impact))
	if resource_type == "tree" and str(resource.get("visual_state", "standing")) == "fallen":
		var fall_key := str(resource.get("id", "%s,%s" % [resource.get("x", 0), resource.get("y", 0)]))
		if not _resource_fall_started_ms.has(fall_key):
			_resource_fall_started_ms[fall_key] = _visual_msec()
		var elapsed := float(_visual_msec() - int(_resource_fall_started_ms[fall_key])) * 0.001
		var fall_progress := clampf(elapsed / 0.72, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - fall_progress, 3.0)
		_canvas().draw_set_transform(tile_center + Vector2(0, 7), eased * 1.42, Vector2.ONE)
		_draw_weather_sprite(
			_resource_atlas,
			Rect2(Vector2(-width * 0.5, -height), Vector2(width, height)),
			source
		)
		_canvas().draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return true
	if resource_type == "tree" and float(resource.get("growth", 1.0)) > 0.40:
		var orchard := str(resource.get("orchard_stage", ""))
		var chop_progress := _active_chop_progress(resource)
		var impact_shake := 0.0
		if chop_progress >= 0.0:
			impact_shake = sin(float(_visual_msec()) * 0.034) * 0.035
		var sway := _wind_angle(tile_center, 1.25) + impact_shake
		var foliage := Color.WHITE
		var deciduous := not sprite_key.contains("conifer")
		if deciduous:
			foliage = Color.WHITE.lerp(Color("d5ac78"),.2+_season_progress*.8) if _season == "AUTUMN" else Color("a5b0ad") if _season == "WINTER" else Color("a5b0ad").lerp(Color("c5dfae"),.3+_season_progress*.7) if _season == "SPRING" else Color.WHITE
		_canvas().draw_set_transform(tile_center + Vector2(0, 7), sway, Vector2.ONE)
		_draw_weather_sprite(
			_resource_atlas,
			Rect2(Vector2(-width * 0.5, -height), Vector2(width, height)),
			source, foliage
		)
		_canvas().draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if deciduous and _season == "AUTUMN" and _draw_detail_level > 0:
			for leaf: int in range(2):
				var age := fposmod(_visual_seconds*.13+tile_center.x*.019+leaf*.5,1.0)
				var at := tile_center+Vector2(sin(age*7+leaf)*width*.22,-height*.65*(1-age))
				_canvas().draw_line(at,at+Vector2(2,1),Color(.70,.46,.20,sin(age*PI)*.7),1.5)
		if orchard == "blossom" and str(resource.get("visual_state", "standing")) == "standing":
			for bloom: int in range(10):
				var at := tile_center + Vector2(sin(bloom*2.4)*width*.23,-height*.57+cos(bloom*1.7)*height*.17)
				_canvas().draw_circle(at,1.8,Color("e5cec1"))
		if chop_progress >= 0.0:
			var pulse: float = absf(sin(float(_visual_msec()) * 0.025))
			for chip_index: int in range(3):
				var chip_angle: float = -2.7 + float(chip_index) * 0.48
				var chip_distance: float = 10.0 + pulse * (7.0 + float(chip_index) * 2.0)
				var chip_position: Vector2 = tile_center + Vector2.from_angle(chip_angle) * chip_distance + Vector2(0, 1)
				_canvas().draw_circle(chip_position, 1.4, Color("d89a57"))
			_canvas().draw_arc(tile_center + Vector2(0, 3), 19.0, PI, TAU, 18, Color(0.96, 0.76, 0.34, 0.35 + pulse * 0.35), 1.5)
		return true
	if resource_type in ["plant", "bush", "reeds", "herb", "cactus"]:
		var flexibility := 2.8 if resource_type in ["plant", "reeds", "herb"] else 1.6
		_canvas().draw_set_transform(tile_center + Vector2(0, 7), _wind_angle(tile_center, flexibility), Vector2.ONE)
		_draw_weather_sprite(
			_resource_atlas,
			Rect2(Vector2(-width * 0.5, -height), Vector2(width, height)),
			source
		)
		_canvas().draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return true
	_draw_weather_sprite(_resource_atlas, destination, source)
	return true


static func animal_frame_region(values: Array, atlas: String) -> Rect2:
	# v4 artwork has nonuniform row spacing; config coordinates identify logical cells.
	var rows: Array[int] = [0, 214, 414, 574, 728, 899, 1080, 1250, 1448]
	var columns: Array[int] = [0, 190, 380, 548, 736, 914, 1086]
	if atlas == "secondary":
		rows = [0, 218, 411, 574, 774, 959, 1135, 1280, 1448]
		columns = [0, 188, 365, 551, 732, 913, 1086]
	var row := clampi(int(float(values[1]) / 181.0), 0, 7)
	var column := clampi(int(float(values[0]) / 181.0), 0, 5)
	if atlas == "secondary" and row == 3 and column == 3:
		return Rect2(566, 574, 144, 200) # Upright bear; exclude the neighboring resting pose.
	return Rect2(columns[column], rows[row], columns[column + 1] - columns[column], rows[row + 1] - rows[row])


func _active_chop_progress(resource: Dictionary) -> float:
	var resource_id := str(resource.get("id", ""))
	return float(_active_chops.get(resource_id, -1.0))


func _diamond_at(center: Vector2) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0, -tile_height * 0.5),
		center + Vector2(tile_width * 0.5, 0),
		center + Vector2(0, tile_height * 0.5),
		center + Vector2(-tile_width * 0.5, 0)
	])


func _sort_coordinates(a: Vector2i, b: Vector2i) -> bool:
	var a_depth := a.x + a.y
	var b_depth := b.x + b.y
	if a_depth == b_depth:
		return a.x < b.x
	return a_depth < b_depth


func _sort_resources(a: Dictionary, b: Dictionary) -> bool:
	var a_depth: int = int(a["x"]) + int(a["y"])
	var b_depth: int = int(b["x"]) + int(b["y"])
	return a_depth < b_depth


func _refresh_resource_positions() -> void:
	_effect_resources.clear()
	for resource: Dictionary in _resources:
		_effect_resources[str(resource.get("id", ""))] = resource
	_resource_positions.clear()
	for resource: Dictionary in _resources:
		_resource_positions[Vector2i(int(resource["x"]), int(resource["y"]))] = true


func _rebuild_draw_order() -> void:
	for node in _depth_items.values():
		node.queue_free()
	_depth_items.clear()
	if not _is_dynamic_layer:
		_cache_mountain_profiles()
	_ordered_coordinates.clear()
	for coordinate: Vector2i in _tiles:
		if _is_coordinate_visible(coordinate):
			_ordered_coordinates.append(coordinate)
	_ordered_coordinates.sort_custom(_sort_coordinates)
	_cap_color_cache.clear()
	_effect_coordinates.clear()
	for coordinate: Vector2i in _ordered_coordinates:
		if _water_profiles.has(coordinate) or posmod(coordinate.x * 17 + coordinate.y * 31,5) == 0:
			_effect_coordinates.append(coordinate)
	_terrain_positions.clear()
	for coordinate: Vector2i in _ordered_coordinates:
		_terrain_positions[coordinate] = ground_to_local(coordinate)
	if not _is_dynamic_layer:
		_ordered_resources.clear()
		_ordered_structures.clear()
		_rebuild_terrain_mesh()
		return
	_ordered_resources = _resources.filter(func(resource: Dictionary) -> bool:
		return _is_coordinate_visible(Vector2i(int(resource["x"]), int(resource["y"])))
	)
	_ordered_resources.sort_custom(_sort_resources)
	_ordered_structures = _structures.filter(func(structure: Dictionary) -> bool:
		return _is_coordinate_visible(Vector2i(int(structure["x"]), int(structure["y"])))
	)
	_ordered_structures.sort_custom(_sort_resources)
	_static_depth_objects.clear()
	for coordinate: Vector2i in _ordered_coordinates:
		var height := Elevation.ground_level(_tiles,coordinate)
		if height > 0:
			var edge := height > Elevation.ground_level(_tiles,coordinate+Vector2i(1,0)) or height > Elevation.ground_level(_tiles,coordinate+Vector2i(0,1))
			if edge:
				_static_depth_objects.append({"kind":"terrace","edge":edge,"data":{"x":coordinate.x,"y":coordinate.y,"id":"ground"},"base":_terrain_positions[coordinate],"sort_y":(coordinate.x+coordinate.y)*tile_height*.5-.1})
		if not _tiles[coordinate].get("metadata",{}).get("cave",{}).is_empty():
			_static_depth_objects.append({"kind":"entrance","data":{"x":coordinate.x,"y":coordinate.y,"id":"cave"},"base":map_to_local(coordinate),"sort_y":(coordinate.x+coordinate.y)*tile_height*.5})
	for pair: Array in [["resource",_ordered_resources],["structure",_ordered_structures]]:
		for data: Dictionary in pair[1]:
			_static_depth_objects.append({"kind":pair[0],"data":data,"base":map_to_local(Vector2i(data.x,data.y)),"sort_y":(float(data.x)+float(data.y))*tile_height*.5})

	for at: Vector2i in _mountain_profiles:
		_static_depth_objects.append({"kind":"mountain","data":{"x":at.x,"y":at.y,"id":"ridge"},"base":map_to_local(at),"sort_y":(at.x+at.y)*tile_height*.5})
	_static_depth_objects.sort_custom(_sort_ground_objects)



func _rebuild_terrain_mesh() -> void:
	var corner_colors := {}
	var corners := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]
	# One cached mesh replaces thousands of individual ground/texture commands.
	# Rebuild only when world data or the streamed chunk window changes.
	if not _terrain_mesh_dirty:
		return
	_terrain_mesh_dirty = false
	if _terrain_mesh == null:
		_terrain_mesh = MeshInstance2D.new()
		_terrain_mesh.self_modulate = preload("res://scripts/world/RealmStyle.gd").WORLD_TINT
		_terrain_mesh.z_index = -1
		var surface_material := ShaderMaterial.new()
		surface_material.shader = preload("res://scripts/world/TerrainSurface.gdshader")
		_terrain_mesh.material = surface_material
		_update_season_shader()
		add_child(_terrain_mesh)
	_terrain_mesh.texture = _environment_atlas
	_terrain_mesh.visible = not (underwater_view or cave_view)
	if _ordered_coordinates.is_empty():
		_terrain_mesh.mesh = null
		return
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var surface := PackedVector2Array([Vector2(104, 61), Vector2(162, 96), Vector2(104, 132), Vector2(47, 96)])
	var aliases := {"forest": "grass", "mountain": "stone", "ocean": "water", "wetland": "water", "desert": "sand", "tundra": "snow", "ice": "snow", "meadow": "grass", "swamp": "water", "savanna": "sand", "volcanic": "stone"}
	for coordinate: Vector2i in _ordered_coordinates:
		var data: Dictionary = _tiles[coordinate]
		var terrain := str(data.get("terrain", "grass")).to_lower()
		var region: Array = _terrain_sprite_regions.get(aliases.get(terrain, terrain), [])
		var textured := region.size() == 4 and _environment_atlas != null
		var diamond := _diamond_at(ground_to_local(coordinate))
		var vertex_start := vertices.size()
		var shift := posmod(coordinate.x * 17 + coordinate.y * 31 + int(data.get("metadata", {}).get("variant", 0)), 4)
		for index: int in range(4):
			vertices.append(Vector3(diamond[index].x, diamond[index].y, 0))
			var corner: Vector2i = coordinate + corners[index]
			if not corner_colors.has(corner):
				corner_colors[corner] = _blended_ground_color(coordinate, index)
			colors.append(corner_colors[corner])
			uvs.append((Vector2(float(region[0]), float(region[1])) + surface[(index + shift) % 4]) / _environment_atlas.get_size() if textured else Vector2.ZERO)
		for index: int in [0, 1, 2, 0, 2, 3]:
			indices.append(vertex_start + index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_terrain_mesh.mesh = mesh
	_rebuild_scenery()


func _is_on_screen(local_position: Vector2, margin: float) -> bool:
	# The view rectangle is calculated once per draw. Previously every tile did a
	# canvas transform and allocated a viewport rectangle, which dominated large maps.
	return (_tile_view_rect if margin <= 100.0 else _object_view_rect).has_point(local_position)


func _update_local_view_rect() -> void:
	var canvas_transform := get_global_transform_with_canvas()
	var inverse := canvas_transform.affine_inverse()
	var viewport_size := get_viewport_rect().size
	var top_left := inverse * Vector2.ZERO
	var top_right := inverse * Vector2(viewport_size.x, 0.0)
	var bottom_left := inverse * Vector2(0.0, viewport_size.y)
	var bottom_right := inverse * viewport_size
	var minimum := Vector2(
		minf(minf(top_left.x, top_right.x), minf(bottom_left.x, bottom_right.x)),
		minf(minf(top_left.y, top_right.y), minf(bottom_left.y, bottom_right.y))
	)
	var maximum := Vector2(
		maxf(maxf(top_left.x, top_right.x), maxf(bottom_left.x, bottom_right.x)),
		maxf(maxf(top_left.y, top_right.y), maxf(bottom_left.y, bottom_right.y))
	)
	_local_view_rect = Rect2(minimum, maximum - minimum)
	_tile_view_rect = _local_view_rect.grow(100.0)
	_object_view_rect = _local_view_rect.grow(150.0)
	var screen_tile_width := tile_width * absf(canvas_transform.get_scale().x)
	_draw_detail_level = mini(0 if _under_pressure else _quality_detail_cap, 2 if screen_tile_width >= 42.0 else (1 if screen_tile_width >= 22.0 else 0))


func _is_coordinate_visible(coordinate: Vector2i) -> bool:
	var coordinate_chunk := Vector2i(
		floori(float(coordinate.x) / chunk_size),
		floori(float(coordinate.y) / chunk_size)
	)
	return (
		abs(coordinate_chunk.x - _visible_chunk_center.x) <= visible_chunk_radius
		and abs(coordinate_chunk.y - _visible_chunk_center.y) <= visible_chunk_radius
	)


func _rebuild_scenery() -> void:
	if _is_dynamic_layer or _tiles.is_empty():
		return
	if _scenery_mesh == null:
		_scenery_mesh = MeshInstance2D.new()
		_scenery_mesh.self_modulate = preload("res://scripts/world/RealmStyle.gd").WORLD_TINT
		_scenery_mesh.z_index = -1
		add_child(_scenery_mesh)
	_scenery_mesh.mesh = NaturalDetails.build(self, _ordered_coordinates, _tiles, _resources, _structures, TERRAIN_COLORS, _quality_detail_cap, _elevated_scenery)
	if _dynamic_layer != null:
		_dynamic_layer._elevated_scenery = _elevated_scenery
	_scenery_mesh.visible = not (cave_view or underwater_view)


const BIOME_TINTS := {"tropical":Color("448750"),"snowland":Color("dce6ec"),"desert":Color("daa965"),"wetland":Color("527d69"),"forest":Color("577a42")}

func _blended_ground_color(coordinate: Vector2i, corner: int) -> Color:
	# All tiles touching a vertex use the same average: edges share a color.
	var offsets: Array = [[Vector2i.ZERO, Vector2i(-1,0), Vector2i(0,-1), Vector2i(-1,-1)], [Vector2i.ZERO,Vector2i(1,0),Vector2i(0,-1),Vector2i(1,-1)], [Vector2i.ZERO,Vector2i(1,0),Vector2i(0,1),Vector2i(1,1)], [Vector2i.ZERO,Vector2i(-1,0),Vector2i(0,1),Vector2i(-1,1)]][corner]
	var total := Color(0,0,0,0)
	var count := 0.0
	for offset: Vector2i in offsets:
		var at := coordinate + offset
		if not _tiles.has(at):
			continue
		var terrain := str(_tiles[at].get("terrain","grass")).to_lower()
		var tint: Color = TERRAIN_COLORS.get(terrain,FALLBACK_COLOR)
		var biome := str(_tiles[at].get("metadata",{}).get("biome",""))
		if terrain in ["grass","meadow","forest","dirt","sand","savanna","desert"] and BIOME_TINTS.has(biome):
			tint = tint.lerp(BIOME_TINTS[biome],.42)
		if terrain in ["water","ocean"]:
			tint = tint.darkened(float(_water_profiles.get(at,{}).get("exposure",0.0)) * 0.14)
		var conditions := _surface_at(at)
		tint = tint.darkened(conditions.y*.16)
		if terrain not in ["water","ocean"]:
			tint = tint.lerp(Color(.88,.94,.98),conditions.x*.92)
		tint.a = .06 if conditions.x > .1 or terrain in ["water","ocean","snow","ice"] else .12
		total += tint
		count += 1.0
	return total / maxf(count,1.0)


func _cache_road_cells() -> void:
	_road_cells.clear()
	for structure: Dictionary in _structures:
		if str(structure.get("structure_type", "")).to_lower() in ["road", "bridge"]:
			_road_cells[Vector2i(int(structure.x), int(structure.y))] = true
	# Adjacent road pieces must refresh when a connection is added or removed.
	for node in _depth_items.values():
		if node.item.get("kind", "") == "structure":
			node.queue_redraw()


func _draw_connected_road(center: Vector2, structure: Dictionary, completed: bool, progress: float) -> void:
	var cell := Vector2i(int(structure.x), int(structure.y))
	var conditions := _surface_at(cell)
	var tint := Color("a29476").darkened(conditions.y * .25).lerp(Color("dce5e8"), conditions.x * .85)
	if not completed:
		tint = tint.darkened(.22)
	var arms := 0
	for offset: Vector2i in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
		if not _road_cells.has(cell + offset):
			continue
		arms += 1
		var end := (center + map_to_local(cell + offset)) * .5
		_canvas().draw_line(center, end, tint.darkened(.15), 15)
		_canvas().draw_line(center, end, tint, 12)
	_canvas().draw_circle(center, 7 if arms > 0 else 10, tint)
	# Small stable flecks replace the repeated oversized paving bars.
	for index: int in range(4 if completed else maxi(1, int(progress * 4))):
		var seed_value := posmod(cell.x * 73 + cell.y * 137 + index * 41, 97)
		var point := center + Vector2(float(seed_value % 11) - 5, float(seed_value % 7) - 3)
		_canvas().draw_line(point, point + Vector2(2, 1), tint.lightened(.12), 1)


func _draw_speech_overlay() -> void:
	# Text and background share the retained overlay canvas, above scenery.
	for key: String in _speech_cues:
		var cue: Dictionary = _speech_cues[key]
		if _visual_seconds - float(cue.started) >= 5.0:
			continue
		var citizen = _depth_items.get("entity:" + key)
		if citizen == null or not citizen.visible:
			continue
		var paragraph: TextParagraph = cue.get("paragraph")
		if paragraph == null or str(cue.get("text", "")).strip_edges().is_empty():
			continue
		var size := paragraph.get_size()
		var anchor: Vector2 = citizen.item.base
		var origin := anchor + Vector2(-size.x * .5, -70 - size.y)
		_canvas().draw_style_box(_speech_bubble_style(), Rect2(origin - Vector2(8,6), size + Vector2(16,12)))
		paragraph.draw(_canvas().get_canvas_item(), origin, Color("23483c"))


func _draw_cargo_overlay() -> void:
	for key: String in _cargo_cues:
		var cue: Dictionary = _cargo_cues[key]
		var age := (_visual_seconds-float(cue.started))/1.2
		if age < 0 or age >= 1:
			continue
		var citizen = _depth_items.get("entity:"+key)
		if citizen == null or not citizen.visible:
			continue
		var hand: Vector2 = citizen.item.base + Vector2(0,-23)
		var deck := map_to_local(Vector2i(int(cue.data.boat_x),int(cue.data.boat_y))) + Vector2(17,-8)
		var t := age*age*(3-2*age)
		if cue.data.direction == "unload":
			t = 1-t
		var position := hand.lerp(deck,t)-Vector2(0,sin(age*PI)*10)
		_canvas().draw_rect(Rect2(position-Vector2(6,5),Vector2(12,10)),Color("957049"))
		_canvas().draw_rect(Rect2(position-Vector2(6,5),Vector2(12,10)),Color("d0ac75"),false,1)
		_canvas().draw_line(position+Vector2(-5,3),position+Vector2(5,-3),Color("60472f"),1)
